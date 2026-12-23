// M4 Neural Engine probe for Qwen4's attention input projections, a study for
// moving them off the GPU in prefill (docs: Splash-fast bench, section 3.8).
//
// It compiles W8A8 and W8A16 MIL programs of the GDN input projection
// (2048 -> 12352) and the QSA q/k/v projection (2048 -> 9216) through
// ane::Program, the client Splash's FFN split uses, with the weights as
// inputs (one program serves every layer, as ops::AneFfn does), and reports
// per program:
// - compile + load time, in a fresh cache directory;
// - the host's memory over the load and the evaluations, against this
//   process's own footprint: the ANE service holds a loaded program's
//   intermediate values outside Metal, which only the host's free memory
//   shows (docs/internals.md, Neural Engine prefill);
// - each function's evaluation time, alone and chained back to back;
// - the error against a CPU reference over sampled token columns.
//
// Only the ANE and IOSurfaces run here: the Metal backend wraps the surfaces
// and makes the shared event, and no GPU kernel is dispatched.

#include "AwakeClock.hpp"
#include "ane/Program.hpp"
#include "metal/MetalBackend.hpp"

#import <Foundation/Foundation.h>

#include <mach/mach.h>
#include <unistd.h>

#include <algorithm>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdint>
#include <cstdio>
#include <filesystem>
#include <iostream>
#include <memory>
#include <mutex>
#include <optional>
#include <random>
#include <string>
#include <thread>
#include <tuple>
#include <vector>

using namespace splash;
using Element = ane::Surface::Element;

namespace {

constexpr uint32_t kHidden = 2048, kGdn = 12352, kQsa = 9216, kMaxRows = 2048;
constexpr double kUnit = 128.0;

struct Mem final {
  int64_t free = 0, speculative = 0, inactive = 0, active = 0, wired = 0, compressor = 0, footprint = 0;
};
Mem sample() {
  vm_statistics64_data_t s{};
  mach_msg_type_number_t count = HOST_VM_INFO64_COUNT;
  host_statistics64(mach_host_self(), HOST_VM_INFO64, reinterpret_cast<host_info64_t>(&s), &count);
  vm_size_t page = 0;
  host_page_size(mach_host_self(), &page);
  task_vm_info_data_t t{};
  mach_msg_type_number_t tc = TASK_VM_INFO_COUNT;
  task_info(mach_task_self(), TASK_VM_INFO, reinterpret_cast<task_info_t>(&t), &tc);
  const auto bytes = [&](uint64_t pages) { return static_cast<int64_t>(pages * page); };
  return {bytes(s.free_count), bytes(s.speculative_count), bytes(s.inactive_count), bytes(s.active_count),
          bytes(s.wire_count), bytes(s.compressor_page_count), static_cast<int64_t>(t.phys_footprint)};
}
Mem settled() {
  std::this_thread::sleep_for(std::chrono::milliseconds(1500));
  return sample();
}
double mib(int64_t bytes) { return double(bytes) / (1024.0 * 1024.0); }
// The host's memory taken from free (free + speculative) between two samples,
// the wired growth, and this process's own footprint growth.
std::string delta(const Mem &a, const Mem &b) {
  char text[200];
  std::snprintf(text, sizeof text, "host_used=%+.0f wired=%+.0f own=%+.0f MiB",
                mib((a.free + a.speculative) - (b.free + b.speculative)), mib(b.wired - a.wired),
                mib(b.footprint - a.footprint));
  return text;
}

std::string dims(uint64_t rows, uint64_t width) {
  return "[1, 1, " + std::to_string(rows) + ", " + std::to_string(width) + "]";
}
std::string tensor(const char *type, uint64_t rows, uint64_t width) {
  return std::string("tensor<") + type + ", " + dims(rows, width) + ">";
}
std::string fp16(double value) {
  char text[32];
  std::snprintf(text, sizeof text, "fp16(%a)", value);
  return text;
}

struct Surfaces final {
  ane::Surface x8, x16, tx, w, w16, s, g, y;
};
// Q8_0's group: 32 inputs share one fp16 scale.
constexpr uint32_t kGroup = 32;

// W8A16 over Q8_0's own codes and per-group scales, so that the weights the
// ANE multiplies are Q8_0's exactly: w_d[n, k] = code[n, k] * g[n, k / 32].
std::string groupFunction(const Surfaces &m, const std::string &name, uint32_t n, uint32_t rows) {
  std::string body;
  const auto line = [&](const std::string &text) { body += "        " + text + ";\n"; };
  const std::string groups = std::to_string(kHidden / kGroup), nn = std::to_string(n);
  const std::string params = m.x16.bufferType(kHidden, rows) + " x, " + m.w.bufferType(n, kHidden) + " w, " +
                             m.g.bufferType(n, kHidden / kGroup) + " g";
  line(tensor("fp16", kHidden, rows) + " x_d = tensor_buffer_to_tensor<ios17>(input = x)");
  line(tensor("int8", n, kHidden) + " w_t = tensor_buffer_to_tensor<ios17>(input = w)");
  line(tensor("fp16", n, kHidden / kGroup) + " g_t = tensor_buffer_to_tensor<ios17>(input = g)");
  line(tensor("fp16", n, kHidden) + " w_c = dequantize(input = w_t, scale = fp16(1))");
  line("tensor<fp16, [1, " + nn + ", " + groups + ", 32]> w_r = reshape(x = w_c, shape = tensor<int32, [4]>([1, " +
       nn + ", " + groups + ", 32]))");
  line("tensor<fp16, [1, " + nn + ", " + groups + ", 1]> g_r = reshape(x = g_t, shape = tensor<int32, [4]>([1, " + nn +
       ", " + groups + ", 1]))");
  line("tensor<fp16, [1, " + nn + ", " + groups + ", 32]> w_s = mul(x = w_r, y = g_r)");
  line(tensor("fp16", n, kHidden) + " w_d = reshape(x = w_s, shape = tensor<int32, [4]>(" + dims(n, kHidden) + "))");
  line(tensor("fp16", n, rows) +
       " m = matmul(transpose_x = bool(false), transpose_y = bool(false), x = w_d, y = x_d)");
  line(m.y.bufferType(n, rows) + " y = tensor_to_tensor_buffer<ios17>(input = m" +
       ", interleave_factors = tensor<uint8, [4]>([1, 1, 1, 1]), strides = tensor<int64, [4]>(" + m.y.strides(n) +
       "))");
  return "    func " + name + "<ios18>(" + params + ") {\n" + body + "    } -> (y);\n";
}

// One function: y[N, R] = (W8 x) * s * (tx for A8), as ops::AneFfn's projections;
// with fp16 weights (w16), y = W16 x, no scales.
std::string function(const Surfaces &m, const std::string &name, uint32_t n, uint32_t rows, bool a8,
                     bool w16 = false) {
  std::string params, body;
  const auto line = [&](const std::string &text) { body += "        " + text + ";\n"; };
  const std::string unit = fp16(1.0 / kUnit);
  if (a8) {
    params = m.x8.bufferType(kHidden, rows) + " x, " + m.tx.bufferType(1, rows) + " tx, ";
    line(tensor("int8", kHidden, rows) + " x_t = tensor_buffer_to_tensor<ios17>(input = x)");
    line(tensor("fp16", 1, rows) + " tx_t = tensor_buffer_to_tensor<ios17>(input = tx)");
    line(tensor("fp16", kHidden, rows) + " x_d = dequantize(input = x_t, scale = " + unit + ")");
  } else {
    params = m.x16.bufferType(kHidden, rows) + " x, ";
    line(tensor("fp16", kHidden, rows) + " x_d = tensor_buffer_to_tensor<ios17>(input = x)");
  }
  if (w16) {
    params += m.w16.bufferType(n, kHidden) + " w";
    line(tensor("fp16", n, kHidden) + " w_t = tensor_buffer_to_tensor<ios17>(input = w)");
    line(tensor("fp16", n, rows) +
         " m = matmul(transpose_x = bool(false), transpose_y = bool(false), x = w_t, y = x_d)");
    line(m.y.bufferType(n, rows) + " y = tensor_to_tensor_buffer<ios17>(input = m" +
         ", interleave_factors = tensor<uint8, [4]>([1, 1, 1, 1]), strides = tensor<int64, [4]>(" + m.y.strides(n) +
         "))");
    return "    func " + name + "<ios18>(" + params + ") {\n" + body + "    } -> (y);\n";
  }
  params += m.w.bufferType(n, kHidden) + " w, " + m.s.bufferType(n, 1) + " s";
  line(tensor("int8", n, kHidden) + " w_t = tensor_buffer_to_tensor<ios17>(input = w)");
  line(tensor("fp16", n, 1) + " s_t = tensor_buffer_to_tensor<ios17>(input = s)");
  line(tensor("fp16", n, kHidden) + " w_d = dequantize(input = w_t, scale = " + unit + ")");
  line(tensor("fp16", n, rows) +
       " m = matmul(transpose_x = bool(false), transpose_y = bool(false), x = w_d, y = x_d)");
  line(tensor("fp16", n, rows) + " ms = mul(x = m, y = s_t)");
  const std::string out = a8 ? "mt" : "ms";
  if (a8) line(tensor("fp16", n, rows) + " mt = mul(x = ms, y = tx_t)");
  line(m.y.bufferType(n, rows) + " y = tensor_to_tensor_buffer<ios17>(input = " + out +
       ", interleave_factors = tensor<uint8, [4]>([1, 1, 1, 1]), strides = tensor<int64, [4]>(" + m.y.strides(n) +
       "))");
  return "    func " + name + "<ios18>(" + params + ") {\n" + body + "    } -> (y);\n";
}

struct Fn final {
  std::string name;
  uint32_t n, rows;
  bool a8, w16 = false, group = false;
};

template <class T> T &at(const ane::Surface &surface, uint32_t row, uint32_t column) {
  return static_cast<T *>(surface.buffer.contents())[uint64_t{row} * (surface.strideBytes / sizeof(T)) + column];
}

class Runner final {
public:
  explicit Runner(metal::MetalBackend &backend) : event_(backend.newSharedEvent()) {}
  // Chains `count` evaluations of `binding`, each after the one before, and
  // returns the milliseconds from the first's start to the last's report, or
  // none if one failed or did not report in time.
  std::optional<double> chain(ane::Program &program, const ane::Program::Binding &binding, uint32_t count) {
    struct Report final {
      std::mutex mutex;
      std::condition_variable changed;
      uint32_t done = 0;
      bool failed = false;
    };
    const auto report = std::make_shared<Report>();
    const uint64_t first = ++value_;
    for (uint32_t i = 0; i < count; ++i) {
      const uint64_t wait = value_, signal = ++value_;
      program.enqueue(binding, event_, wait, signal, [report](bool success) {
        std::lock_guard lock(report->mutex);
        ++report->done;
        report->failed = report->failed || !success;
        report->changed.notify_all();
      });
    }
    const auto start = AwakeClock::now();
    event_.signal(first);
    std::unique_lock lock(report->mutex);
    const bool all = report->changed.wait_until(lock, start + std::chrono::seconds(30),
                                                [&] { return report->done == count; });
    if (!all || report->failed) return std::nullopt;
    return std::chrono::duration<double, std::milli>(AwakeClock::now() - start).count();
  }

private:
  metal::SharedEvent event_;
  uint64_t value_ = 0;
};

// The relative RMS error of y's leading `rows` columns of `n` rows against
// the CPU, over a few sampled token columns.
double error(const Surfaces &m, uint32_t n, uint32_t rows, bool a8, bool w16) {
  double diff = 0, ref = 0;
  for (const uint32_t t : {0u, rows / 3, rows / 2, rows - 1}) {
    for (uint32_t row = 0; row < n; ++row) {
      double sum = 0;
      for (uint32_t k = 0; k < kHidden; ++k) {
        const double x = a8 ? double(at<int8_t>(m.x8, k, t)) / kUnit : double(float(at<_Float16>(m.x16, k, t)));
        sum += (w16 ? double(float(at<_Float16>(m.w16, row, k))) : double(at<int8_t>(m.w, row, k)) / kUnit) * x;
      }
      if (!w16) sum *= double(float(at<_Float16>(m.s, row, 0)));
      if (a8) sum *= double(float(at<_Float16>(m.tx, 0, t)));
      const double got = double(float(at<_Float16>(m.y, row, t)));
      diff += (got - sum) * (got - sum);
      ref += sum * sum;
    }
  }
  return std::sqrt(diff / std::max(ref, 1e-30));
}

// The same against the group-scaled weights of groupFunction.
double groupError(const Surfaces &m, uint32_t n, uint32_t rows) {
  double diff = 0, ref = 0;
  for (const uint32_t t : {0u, rows / 3, rows / 2, rows - 1}) {
    for (uint32_t row = 0; row < n; ++row) {
      double sum = 0;
      for (uint32_t k = 0; k < kHidden; ++k)
        sum += double(at<int8_t>(m.w, row, k)) * double(float(at<_Float16>(m.g, row, k / kGroup))) *
               double(float(at<_Float16>(m.x16, k, t)));
      const double got = double(float(at<_Float16>(m.y, row, t)));
      diff += (got - sum) * (got - sum);
      ref += sum * sum;
    }
  }
  return std::sqrt(diff / std::max(ref, 1e-30));
}

void run(metal::MetalBackend &backend, Surfaces &m, const std::string &label, const std::vector<Fn> &fns,
         uint32_t repeats) {
  std::string text = "program(1.3)\n{\n";
  for (const Fn &fn : fns)
    text += fn.group ? groupFunction(m, fn.name, fn.n, fn.rows) : function(m, fn.name, fn.n, fn.rows, fn.a8, fn.w16);
  text += "}\n";
  const std::filesystem::path cache =
      std::filesystem::temp_directory_path() / ("splash-ane-probe-" + std::to_string(getpid()) + "-" + label);
  std::filesystem::remove_all(cache);
  std::filesystem::create_directories(cache);
  const ane::Program::Limits limits{std::chrono::seconds(300), [] { return false; }};
  Runner runner(backend);
  for (uint32_t pass = 1; pass <= repeats; ++pass) {
    const Mem before = settled();
    const auto t0 = AwakeClock::now();
    std::optional<ane::Program> program;
    try {
      program.emplace(text, std::span<const uint8_t>{}, limits, cache);
    } catch (const std::exception &e) {
      std::cout << "[" << label << " pass " << pass << "] COMPILE/LOAD FAILED: " << e.what() << "\n";
      return;
    }
    const double loadMs = std::chrono::duration<double, std::milli>(AwakeClock::now() - t0).count();
    const Mem loaded = settled();
    std::cout << "[" << label << " pass " << pass << "] functions=" << fns.size() << " compile+load=" << loadMs
              << " ms  load: " << delta(before, loaded) << "\n";
    for (const Fn &fn : fns) {
      const uint32_t procedure = program->procedure(fn.name);
      std::vector<ane::Surface> inputs;
      for (const std::string &name : program->inputs(procedure)) {
        if (name == "x") inputs.push_back(fn.a8 ? m.x8 : m.x16);
        else if (name == "g") inputs.push_back(m.g);
        else if (name == "tx") inputs.push_back(m.tx);
        else if (name == "w") inputs.push_back(m.w);
        else if (name == "s") inputs.push_back(m.s);
        else throw std::runtime_error("unknown input " + name);
      }
      const ane::Program::Binding binding = program->bind(procedure, inputs, m.y);
      // Warm the ANE (power-on and program load after idle), then one alone and a chain.
      const std::optional<double> warm = runner.chain(*program, binding, 2);
      const std::optional<double> single = runner.chain(*program, binding, 1);
      const std::optional<double> chained = runner.chain(*program, binding, 16);
      const double err =
          (warm && pass == 1) ? (fn.group ? groupError(m, fn.n, fn.rows) : error(m, fn.n, fn.rows, fn.a8, fn.w16)) : -1;
      std::printf("  %-16s N=%5u R=%4u  single=%7.2f ms  chained=%7.2f ms/eval  %s\n", fn.name.c_str(), fn.n,
                  fn.rows, single.value_or(-1), chained ? *chained / 16.0 : -1.0,
                  err >= 0 ? ("rel_rms_err=" + std::to_string(err)).c_str() : "");
      if (!warm || !single || !chained) std::cout << "  EVALUATION FAILED\n";
    }
    const Mem evaluated = settled();
    std::cout << "  after evaluations: " << delta(before, evaluated) << "\n";
    try {
      program->unload(limits);
    } catch (const std::exception &e) {
      std::cout << "  unload failed: " << e.what() << "\n";
    }
    const Mem unloaded = settled();
    std::cout << "  after unload: " << delta(before, unloaded) << "\n";
    program.reset();
  }
  std::filesystem::remove_all(cache);
}

} // namespace

int main(int argc, char **argv) {
  if (argc != 2 && argc != 3) {
    std::cerr << "usage: ane-projection-probe METALLIB [all|w16|group|mem|load:DUTY:SECONDS]\n";
    return 2;
  }
  if (const std::optional<std::string> why = ane::unavailable()) {
    std::cout << "ANE unavailable: " << *why << "\n";
    return 1;
  }
  try {
    metal::MetalBackend backend(argv[1]);
    const Mem start = settled();
    Surfaces m;
    m.x8 = ane::Surface::create(backend, kHidden, kMaxRows, Element::Int8);
    m.x16 = ane::Surface::create(backend, kHidden, kMaxRows, Element::Float16);
    m.tx = ane::Surface::create(backend, 1, kMaxRows, Element::Float16);
    m.w = ane::Surface::create(backend, kGdn, kHidden, Element::Int8);
    m.w16 = ane::Surface::create(backend, kGdn, kHidden, Element::Float16);
    m.s = ane::Surface::create(backend, kGdn, 1, Element::Float16);
    m.g = ane::Surface::create(backend, kGdn, kHidden / kGroup, Element::Float16);
    m.y = ane::Surface::create(backend, kGdn, kMaxRows, Element::Float16);
    std::mt19937 rng(20261223);
    std::uniform_int_distribution<int> i8(-127, 127);
    std::normal_distribution<float> normal(0.0f, 1.0f);
    for (uint32_t k = 0; k < kHidden; ++k)
      for (uint32_t t = 0; t < kMaxRows; ++t) {
        at<int8_t>(m.x8, k, t) = static_cast<int8_t>(i8(rng));
        at<_Float16>(m.x16, k, t) = _Float16(normal(rng));
      }
    for (uint32_t t = 0; t < kMaxRows; ++t) at<_Float16>(m.tx, 0, t) = _Float16(0.5f + 0.5f * (t % 7) / 7.0f);
    for (uint32_t row = 0; row < kGdn; ++row) {
      for (uint32_t k = 0; k < kHidden; ++k) {
        at<int8_t>(m.w, row, k) = static_cast<int8_t>(i8(rng));
        at<_Float16>(m.w16, row, k) = _Float16(float(at<int8_t>(m.w, row, k)) * 0.03f / float(kUnit));
      }
      at<_Float16>(m.s, row, 0) = _Float16(0.02f + 0.02f * (row % 5) / 5.0f);
      for (uint32_t group = 0; group < kHidden / kGroup; ++group)
        at<_Float16>(m.g, row, group) = _Float16(0.0002f + 0.0003f * ((row * 7 + group) % 11) / 11.0f);
    }
    const Mem surfaced = settled();
    std::cout << "device surfaces (x8 x16 tx w s y): " << delta(start, surfaced) << "\n";

    const auto gdn = [](uint32_t rows, bool a8) {
      return Fn{std::string("gdn_") + (a8 ? "a8_" : "a16_") + std::to_string(rows), kGdn, rows, a8};
    };
    const auto qsa = [](uint32_t rows, bool a8) {
      return Fn{std::string("qsa_") + (a8 ? "a8_" : "a16_") + std::to_string(rows), kQsa, rows, a8};
    };
    const std::string mode = argc == 3 ? argv[2] : "all";
    if (mode == "all") {
      // 1. W8A8 GDN at the chunk sizes a prefill command takes.
      run(backend, m, "gdn-a8", {gdn(512, true), gdn(1024, true), gdn(2048, true)}, 2);
      // 2. W8A16 GDN: no activation quantization.
      run(backend, m, "gdn-a16", {gdn(512, false), gdn(1024, false), gdn(2048, false)}, 2);
      // 3. GDN and QSA together, as one program would serve both.
      run(backend, m, "gdn+qsa-a8", {gdn(1024, true), gdn(2048, true), qsa(1024, true), qsa(2048, true)}, 1);
      // 4. Every 128 rows from 512 to 2048 (13 functions), as ops::AneFfn's one-step program.
      std::vector<Fn> all;
      for (uint32_t rows = 512; rows <= 2048; rows += 128) all.push_back(gdn(rows, true));
      run(backend, m, "gdn-a8-13fn", all, 1);
    }
    if (mode == "all" || mode == "w16") {
      // 5. W16A16: fp16 weights the GPU dequantizes from Q8_0, no int8 step at all.
      const auto w16 = [](const char *name, uint32_t n, uint32_t rows) {
        return Fn{std::string(name) + "_w16_" + std::to_string(rows), n, rows, false, true};
      };
      run(backend, m, "w16a16",
          {w16("gdn", kGdn, 512), w16("gdn", kGdn, 1024), w16("gdn", kGdn, 2048), w16("qsa", kQsa, 2048)}, 2);
    }
    if (mode == "all" || mode == "group") {
      // 6. W8A16 over Q8_0's codes and per-group scales: Q8_0's weights exactly.
      const auto group = [](const char *name, uint32_t n, uint32_t rows) {
        return Fn{std::string(name) + "_g32_" + std::to_string(rows), n, rows, false, false, true};
      };
      run(backend, m, "g32",
          {group("gdn", kGdn, 1024), group("gdn", kGdn, 2048), group("qsa", kQsa, 1024), group("qsa", kQsa, 2048)},
          2);
    }
    if (mode.rfind("load", 0) == 0) {
      // 8. Background ANE load for a GPU-interference check: the W8A16-g32 GDN
      // projection of 2048 rows, back to back in chains of 8, at duty D% (load:D:SECONDS),
      // so that a GPU prefill run beside it shows what the ANE's work costs the GPU.
      const size_t c1 = mode.find(':'), c2 = mode.find(':', c1 + 1);
      const double duty = std::stod(mode.substr(c1 + 1, c2 - c1 - 1)) / 100.0;
      const double seconds = std::stod(mode.substr(c2 + 1));
      const ane::Program::Limits limits{std::chrono::seconds(300), [] { return false; }};
      const std::filesystem::path cache =
          std::filesystem::temp_directory_path() / ("splash-ane-probe-" + std::to_string(getpid()) + "-load");
      std::filesystem::create_directories(cache);
      Runner runner(backend);
      {
        ane::Program program("program(1.3)\n{\n" + groupFunction(m, "load_g32_2048", kGdn, 2048) + "}\n",
                             std::span<const uint8_t>{}, limits, cache);
        const uint32_t procedure = program.procedure("load_g32_2048");
        std::vector<ane::Surface> inputs;
        for (const std::string &input : program.inputs(procedure))
          inputs.push_back(input == "x" ? m.x16 : input == "w" ? m.w : m.g);
        const ane::Program::Binding binding = program.bind(procedure, inputs, m.y);
        const auto end = AwakeClock::now() + std::chrono::duration_cast<AwakeClock::duration>(
                                                    std::chrono::duration<double>(seconds));
        double busy = 0;
        uint64_t evaluations = 0;
        const auto begin = AwakeClock::now();
        std::cout << "[load] start duty=" << duty * 100 << "% for " << seconds << " s" << std::endl;
        while (AwakeClock::now() < end) {
          const std::optional<double> ms = runner.chain(program, binding, 8);
          if (!ms) {
            std::cout << "[load] evaluation failed\n";
            break;
          }
          busy += *ms;
          evaluations += 8;
          if (duty < 1.0) std::this_thread::sleep_for(std::chrono::duration<double, std::milli>(*ms * (1.0 / duty - 1.0)));
        }
        const double wall = std::chrono::duration<double, std::milli>(AwakeClock::now() - begin).count();
        std::printf("[load] done: %llu evaluations, %.2f ms/eval, ANE busy %.1f%% of %.1f s\n",
                    static_cast<unsigned long long>(evaluations), busy / std::max<uint64_t>(evaluations, 1),
                    100.0 * busy / wall, wall / 1000.0);
      }
      std::filesystem::remove_all(cache);
    }
    if (mode == "mem") {
      // 7. The service's memory per loaded program, from 8 programs held at once
      // (each a distinct compile, as a program per function holds its own).
      constexpr uint32_t kPrograms = 8;
      const ane::Program::Limits limits{std::chrono::seconds(300), [] { return false; }};
      const std::filesystem::path cache =
          std::filesystem::temp_directory_path() / ("splash-ane-probe-" + std::to_string(getpid()) + "-mem");
      std::filesystem::remove_all(cache);
      std::filesystem::create_directories(cache);
      Runner runner(backend);
      // Each variant: a program's functions (name, N, group-scaled?, a8?).
      struct Variant final {
        const char *label;
        std::vector<std::tuple<std::string, uint32_t, bool, bool>> functions;
      };
      const std::vector<Variant> variants = {
          {"W8A8 gdn2048", {{"gdn", kGdn, false, true}}},
          {"W8A16-row gdn2048", {{"gdn", kGdn, false, false}}},
          {"W8A16-g32 gdn2048", {{"gdn", kGdn, true, false}}},
          {"W8A16-g32 gdn2048+qsa2048", {{"gdn", kGdn, true, false}, {"qsa", kQsa, true, false}}},
      };
      for (const Variant &variant : variants) {
        const Mem before = settled();
        std::vector<std::unique_ptr<ane::Program>> held;
        for (uint32_t p = 0; p < kPrograms; ++p) {
          std::string text = "program(1.3)\n{\n";
          std::vector<std::string> names;
          for (const auto &[base, n, group, a8] : variant.functions) {
            names.push_back("mem_" + base + (group ? "_g32_" : a8 ? "_a8_" : "_a16_") + std::to_string(p));
            text += group ? groupFunction(m, names.back(), n, 2048) : function(m, names.back(), n, 2048, a8);
          }
          held.push_back(std::make_unique<ane::Program>(text + "}\n", std::span<const uint8_t>{}, limits, cache));
          for (size_t f = 0; f < names.size(); ++f) {
            const bool a8 = std::get<3>(variant.functions[f]);
            const uint32_t procedure = held.back()->procedure(names[f]);
            std::vector<ane::Surface> inputs;
            for (const std::string &input : held.back()->inputs(procedure))
              inputs.push_back(input == "x"    ? (a8 ? m.x8 : m.x16)
                               : input == "tx" ? m.tx
                               : input == "w"  ? m.w
                               : input == "g"  ? m.g
                                               : m.s);
            if (!runner.chain(*held.back(), held.back()->bind(procedure, inputs, m.y), 2))
              std::cout << "  mem evaluation failed\n";
          }
        }
        const Mem loaded = settled();
        std::cout << "[mem " << variant.label << "] " << kPrograms << " programs held: "
                  << delta(before, loaded) << "  per program ~"
                  << mib((before.free + before.speculative) - (loaded.free + loaded.speculative)) / kPrograms
                  << " MiB host, ~" << mib(loaded.wired - before.wired) / kPrograms << " MiB wired\n";
        held.clear();
        const Mem released = settled();
        std::cout << "  after release: " << delta(before, released) << "\n";
      }
      std::filesystem::remove_all(cache);
    }
    const Mem end = settled();
    std::cout << "end vs start: " << delta(start, end) << "\n";
  } catch (const std::exception &e) {
    std::cout << "FAIL " << e.what() << "\n";
    return 1;
  }
  return 0;
}
