// The GDN input projections on the Neural Engine (ops/AneProjection.cpp,
// kernels/prefill/ane_projection.metal), on projections of Qwen4-35B-A3B's
// GDN shape: three Q8_0 segments of 8,192, 4,096 and 64 rows over 2,048
// inputs, fused into a projection of 12,544 outputs (padding included).
// - a chunk of the fewest rows, of a count between two functions and of the
//   most rows, of each of three layers, computes within fp16's error what the
//   GPU's Q8_0 tile computes, and what a CPU sum of the Q8_0 values does, in
//   bf16 rows whose padding columns hold 0;
// - two chunks of one command over three layers, interleaved by layer as a
//   prefill command adds them, compute what each computes in a command alone,
//   bit for bit, and what the GPU computes;
// - the same two chunks in the pipelined order of stage P3 (submit then
//   collect, the next chunk submitted after the one before was collected and
//   before the GPU's work for that chunk, a layer's first chunk submitted
//   beside the layer before's last), with GPU copies between, compute what
//   add() computes, bit for bit; and a submission over an uncollected chunk,
//   a collection with none submitted and a commit with one uncollected throw;
// - a row of activations past fp16's range (6e4 a value: bf16 holds it, the
//   ANE's fp16 overflows) stops the split: finish() reports the command's
//   results unusable, and the split takes no command again. (The ANE
//   saturates an infinite fp16 weight scale to a finite one, so an infinity
//   in the weights alone does not show.)
// - unsupported() refuses one layer, projections of other shapes, a LoRA
//   update and a format other than Q8_0.
// The split runs on the Neural Engine, which every Apple Silicon Mac has.
#include "GgufFormatReference.hpp"
#include "TestBuffers.hpp"
#include "metal/CommandGraph.hpp"
#include "metal/MetalBackend.hpp"
#include "metal/abi/QuantFormat.h"
#include "ops/AneProjection.hpp"
#include "ops/Linear.hpp"
#include "ops/RowCopy.hpp"

#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <iostream>
#include <random>
#include <span>
#include <string>
#include <vector>

using namespace splash;
using namespace splash::ops;
using splash::metal::CommandGraph;
using splash::metal::MetalBackend;
using splash::metal::MetalBuffer;
using splash::test::bf16ToFloat;
using splash::test::floatToBf16;

namespace {

constexpr uint32_t kHidden = 2048, kLayers = 3;
// Qwen4-35B-A3B's GDN input projection: q, k and v (8,192), z (4,096), and
// beta and alpha (2 x 32, padded to a plane tile of 64), within 12,544.
constexpr std::array<uint32_t, 3> kSegments{8192, 4096, 64};
constexpr uint32_t kOutputs = 12544;
// fp16 activations and accumulation over Q8_0's exact weights, against the
// GPU's bf16 tile and a CPU sum: 3.4e-4 measured on an M4; bf16 output
// rounding adds 2^-9.
constexpr double kMaximumError = 4e-3;

std::mt19937 rng(20261223);
int failures = 0;
int sectionFailures = 0;

void fail(const std::string &what) {
  constexpr int kShown = 8;
  if (sectionFailures++ < kShown) std::cout << "  FAIL " << what << '\n';
  ++failures;
}
void section(const std::string &what) {
  std::cout << what << (sectionFailures ? " FAIL (" + std::to_string(sectionFailures) + " failures)" : " ok") << '\n';
  sectionFailures = 0;
}

template <class T> MetalBuffer upload(MetalBackend &backend, const std::vector<T> &values) {
  MetalBuffer buffer = test::sharedBuffer(backend, values.size() * sizeof(T));
  std::memcpy(buffer.contents(), values.data(), values.size() * sizeof(T));
  return buffer;
}
// Rows of a chunk as the prefill arena holds them: kMaximumRows rows, whose
// leading ones hold `x` and the rest 0. The GPU's tiles read whole tiles of
// rows past a chunk's last.
MetalBuffer chunkRows(MetalBackend &backend, const std::vector<uint16_t> &x) {
  MetalBuffer buffer = test::sharedBuffer(backend, uint64_t{AneProjection::kMaximumRows} * kHidden * sizeof(uint16_t));
  std::memset(buffer.contents(), 0, buffer.sizeBytes());
  std::memcpy(buffer.contents(), x.data(), x.size() * sizeof(uint16_t));
  return buffer;
}
MetalBuffer chunkOutput(MetalBackend &backend) {
  return test::sharedBuffer(backend, uint64_t{AneProjection::kMaximumRows} * kOutputs * sizeof(uint16_t));
}

// A layer's projection, and its Q8_0 values in rows of kHidden, kOutputs
// rows, the padding rows 0.
struct Layer final {
  Projection projection;
  std::vector<float> values;
};

Layer layer(MetalBackend &backend) {
  using namespace gguf_reference;
  Layer result;
  result.values.assign(uint64_t{kOutputs} * kHidden, 0.0f);
  BlockWeights weights;
  uint32_t column = 0;
  for (const uint32_t rows : kSegments) {
    const std::vector<uint8_t> native = makeNative(Q80, rows, kHidden, rng);
    const Packed packed = repack(Q80, native, rows, kHidden, nullptr);
    QuantizedSegment segment = QuantizedSegment::planes(GGUF_FMT_Q80, rows, kHidden, upload(backend, packed.w0),
                                                        MetalBuffer{}, upload(backend, packed.meta));
    segment.columnOffset = column;
    weights.segments.push_back(std::move(segment));
    for (uint32_t row = 0; row < rows; ++row)
      rowValues(Q80, native.data() + uint64_t{row} * rowBytes(Q80, kHidden), kHidden,
                result.values.data() + uint64_t{column + row} * kHidden);
    column += rows;
  }
  result.projection = Projection(kOutputs, kHidden, std::move(weights));
  return result;
}

std::vector<uint16_t> normalRows(uint32_t rows) {
  std::normal_distribution<float> normal;
  std::vector<uint16_t> x(uint64_t{rows} * kHidden);
  for (uint16_t &value : x) value = floatToBf16(normal(rng));
  return x;
}

std::vector<float> bf16Values(const MetalBuffer &buffer, uint64_t count) {
  const auto *bits = static_cast<const uint16_t *>(buffer.contents());
  std::vector<float> values(count);
  for (uint64_t i = 0; i < count; ++i) values[i] = bf16ToFloat(bits[i]);
  return values;
}

double relative(std::span<const float> got, std::span<const float> expected) {
  double difference = 0.0, reference = 0.0;
  for (size_t i = 0; i < got.size(); ++i) {
    difference += (double(got[i]) - expected[i]) * (double(got[i]) - expected[i]);
    reference += double(expected[i]) * expected[i];
  }
  return std::sqrt(difference / std::max(reference, 1e-30));
}

// The GPU's projection of `rows` rows of `input`, through the prefill plan.
std::vector<float> gpu(MetalBackend &backend, const Linear &linear, const Projection &projection,
                       const MetalBuffer &input, uint32_t rows) {
  const LinearScratchSize size = linear.scratchSize(projection.shape(), rows);
  const auto bytes = [&](uint64_t count) { return count ? test::sharedBuffer(backend, count) : MetalBuffer{}; };
  const LinearScratch scratch{.input = bytes(size.input), .sums = bytes(size.sums), .partials = bytes(size.partials),
                              .counters = bytes(size.counters)};
  const MetalBuffer output = chunkOutput(backend);
  CommandGraph graph;
  linear.addProjection(graph, input, projection, output, rows, scratch);
  static_cast<void>(backend.submitCommandAsync(graph.command()).wait());
  return bf16Values(output, uint64_t{rows} * kOutputs);
}

// The CPU's sum of the Q8_0 values, columns past the segments 0.
std::vector<float> cpu(const Layer &layer, const std::vector<uint16_t> &x, uint32_t rows) {
  std::vector<float> y(uint64_t{rows} * kOutputs);
  for (uint32_t t = 0; t < rows; ++t)
    for (uint32_t n = 0; n < kOutputs; ++n) {
      double sum = 0.0;
      const float *w = layer.values.data() + uint64_t{n} * kHidden;
      for (uint32_t k = 0; k < kHidden; ++k) sum += double(w[k]) * bf16ToFloat(x[uint64_t{t} * kHidden + k]);
      y[uint64_t{t} * kOutputs + n] = float(sum);
    }
  return y;
}

// Each layer's projection of a chunk of each count of rows, in a command of
// its own from that layer on: its output against the GPU's and the CPU's,
// its padding columns 0.
void chunks(MetalBackend &backend, AneProjection &split, const std::vector<Layer> &layers, const Linear &linear) {
  for (const uint32_t rows : {AneProjection::kMinimumRows, 677u, AneProjection::kMaximumRows}) {
    const std::vector<uint16_t> x = normalRows(rows);
    const MetalBuffer input = chunkRows(backend, x);
    for (uint32_t index = 0; index < kLayers; ++index) {
      const MetalBuffer output = chunkOutput(backend);
      std::memset(output.contents(), 0x5A, output.sizeBytes());
      if (!split.begin()) throw std::runtime_error("ANE projection stopped: " + split.reason());
      CommandGraph graph;
      split.add(graph, index, input, output, rows);
      static_cast<void>(split.commit(graph, {}).wait());
      if (!split.finish()) throw std::runtime_error("ANE projection failed: " + split.reason());
      const std::vector<float> got = bf16Values(output, uint64_t{rows} * kOutputs);
      const std::string label = std::to_string(rows) + " rows of layer " + std::to_string(index);
      for (const float value : got)
        if (!std::isfinite(value)) {
          fail(label + ": an output is not finite");
          break;
        }
      for (uint32_t t = 0; t < rows; ++t)
        for (uint32_t n = 8192 + 4096 + 64; n < kOutputs; ++n)
          if (got[uint64_t{t} * kOutputs + n] != 0.0f) {
            fail(label + ": padding column " + std::to_string(n) + " of row " + std::to_string(t) + " is not 0");
            t = rows;
            break;
          }
      const double toGpu = relative(got, gpu(backend, linear, layers[index].projection, input, rows));
      if (!(toGpu <= kMaximumError)) fail(label + ": " + std::to_string(toGpu) + " from the GPU's");
      // The CPU's sum of a few rows (all of them would take minutes).
      constexpr uint32_t kSampled = 3;
      const std::vector<uint16_t> head(x.begin(), x.begin() + uint64_t{kSampled} * kHidden);
      const double toCpu = relative(std::span(got).first(uint64_t{kSampled} * kOutputs), cpu(layers[index], head, kSampled));
      if (!(toCpu <= kMaximumError)) fail(label + ": " + std::to_string(toCpu) + " from the CPU's");
    }
  }
  section("chunks: 512, 677 and 2,048 rows of each of 3 layers of 12,544 outputs (3 Q8_0 segments) match the GPU "
          "and the CPU within fp16's error, padding 0");
}

// Two chunks of one command over every layer, interleaved by layer, against
// each in a command alone: bit for bit.
void command(MetalBackend &backend, AneProjection &split) {
  constexpr std::array<uint32_t, 2> kRows{2048, 1024};
  std::array<MetalBuffer, 2> inputs, together, alone;
  for (size_t c = 0; c < 2; ++c) {
    inputs[c] = chunkRows(backend, normalRows(kRows[c]));
    together[c] = test::sharedBuffer(backend, uint64_t{kRows[c]} * kOutputs * 2 * kLayers);
    alone[c] = test::sharedBuffer(backend, uint64_t{kRows[c]} * kOutputs * 2 * kLayers);
  }
  const auto view = [&](const MetalBuffer &buffer, size_t c, uint32_t index) {
    const uint64_t bytes = uint64_t{kRows[c]} * kOutputs * 2;
    return backend.view(buffer, index * bytes, bytes);
  };
  if (!split.begin()) throw std::runtime_error("ANE projection stopped: " + split.reason());
  CommandGraph graph;
  for (uint32_t index = 0; index < kLayers; ++index)
    for (size_t c = 0; c < 2; ++c) split.add(graph, index, inputs[c], view(together[c], c, index), kRows[c]);
  static_cast<void>(split.commit(graph, {}).wait());
  if (!split.finish()) throw std::runtime_error("ANE projection failed: " + split.reason());
  for (size_t c = 0; c < 2; ++c) {
    if (!split.begin()) throw std::runtime_error("ANE projection stopped: " + split.reason());
    CommandGraph one;
    for (uint32_t index = 0; index < kLayers; ++index) split.add(one, index, inputs[c], view(alone[c], c, index), kRows[c]);
    static_cast<void>(split.commit(one, {}).wait());
    if (!split.finish()) throw std::runtime_error("ANE projection failed: " + split.reason());
    if (std::memcmp(together[c].contents(), alone[c].contents(), together[c].sizeBytes()) != 0)
      fail("chunk " + std::to_string(c) + " of the command differs from the chunk in a command alone");
  }
  section("command: two chunks (2,048 and 1,024 rows) over 3 layers, interleaved by layer, compute bit for bit what "
          "each computes alone");
}

// The two chunks of command() in stage P3's order: within a layer, chunk 1 is
// submitted once chunk 0 was collected and before the GPU's work after that
// collection (here a copy of chunk 0's output, as the mixer reads it), and the
// next layer's chunk 0 is submitted before the layer's last GPU work, as the
// pipelined loop submits beside the experts. Against add() in the same
// command: bit for bit. Then the order's misuses throw.
void pipelined(MetalBackend &backend, AneProjection &split) {
  constexpr std::array<uint32_t, 2> kRows{2048, 1024};
  std::array<MetalBuffer, 2> inputs, serial, pipe;
  for (size_t c = 0; c < 2; ++c) {
    inputs[c] = chunkRows(backend, normalRows(kRows[c]));
    serial[c] = test::sharedBuffer(backend, uint64_t{kRows[c]} * kOutputs * 2 * kLayers);
    pipe[c] = test::sharedBuffer(backend, uint64_t{kRows[c]} * kOutputs * 2 * kLayers);
  }
  const MetalBuffer copies = test::sharedBuffer(backend, uint64_t{kRows[0]} * kOutputs * 2 * kLayers);
  const auto view = [&](const MetalBuffer &buffer, size_t c, uint32_t index) {
    const uint64_t bytes = uint64_t{kRows[c]} * kOutputs * 2;
    return backend.view(buffer, index * bytes, bytes);
  };
  // Chunk 0's collected rows of a layer, bf16, into that layer's rows of
  // `copies` (RowCopy, a GPU dispatch).
  const auto copy = [&](CommandGraph &graph, uint32_t index) {
    const RowRegion rows{.row = index * kRows[0], .stride = kOutputs, .column = 0};
    RowCopy::add(graph, pipe[0], rows, copies, rows, kRows[0], kOutputs);
  };
  const uint64_t counted = split.served().pipelined;
  if (!split.begin()) throw std::runtime_error("ANE projection stopped: " + split.reason());
  CommandGraph one;
  for (uint32_t index = 0; index < kLayers; ++index)
    for (size_t c = 0; c < 2; ++c) split.add(one, index, inputs[c], view(serial[c], c, index), kRows[c]);
  static_cast<void>(split.commit(one, {}).wait());
  if (!split.finish()) throw std::runtime_error("ANE projection failed: " + split.reason());
  if (split.served().pipelined != counted) fail("a command of add() alone counted as pipelined");

  const uint64_t before = split.served().pipelined;
  if (!split.begin()) throw std::runtime_error("ANE projection stopped: " + split.reason());
  CommandGraph graph;
  split.submit(graph, 0, inputs[0], kRows[0]);
  for (uint32_t index = 0; index < kLayers; ++index) {
    split.collect(graph, view(pipe[0], 0, index));
    split.submit(graph, index, inputs[1], kRows[1]);
    copy(graph, index);
    split.collect(graph, view(pipe[1], 1, index));
    if (index + 1 < kLayers) split.submit(graph, index + 1, inputs[0], kRows[0]);
  }
  static_cast<void>(split.commit(graph, {}).wait());
  if (!split.finish()) throw std::runtime_error("ANE projection failed: " + split.reason());
  if (split.served().pipelined != before + 1) fail("the pipelined command was not counted");
  for (size_t c = 0; c < 2; ++c)
    if (std::memcmp(pipe[c].contents(), serial[c].contents(), pipe[c].sizeBytes()) != 0)
      fail("chunk " + std::to_string(c) + " pipelined differs from add()'s");
  if (std::memcmp(copies.contents(), serial[0].contents(), copies.sizeBytes()) != 0)
    fail("the GPU's copy after a collection read other than the collected output");

  const auto throws = [&](const char *what, auto &&body) {
    if (!split.begin()) throw std::runtime_error("ANE projection stopped: " + split.reason());
    CommandGraph misuse;
    bool threw = false;
    try {
      body(misuse);
    } catch (const std::logic_error &) {
      threw = true;
    }
    if (!threw) fail(std::string(what) + " did not throw");
  };
  throws("a submission over an uncollected chunk", [&](CommandGraph &g) {
    split.submit(g, 0, inputs[0], kRows[0]);
    split.submit(g, 0, inputs[1], kRows[1]);
  });
  throws("a collection with none submitted",
         [&](CommandGraph &g) { split.collect(g, view(pipe[0], 0, 0)); });
  throws("a commit with a chunk uncollected", [&](CommandGraph &g) {
    split.submit(g, 0, inputs[0], kRows[0]);
    static_cast<void>(split.commit(g, {}));
  });
  if (split.retired()) fail("a misuse stopped the split");
  section("pipelined: two chunks over 3 layers in stage P3's order, GPU work between, compute bit for bit what "
          "add() computes; misuses of the order throw");
}

void overflow(MetalBackend &backend, const std::vector<Layer> &layers) {
  std::vector<const Projection *> projections;
  for (const Layer &l : layers) projections.push_back(&l.projection);
  AneProjection split(backend, projections, [] { return false; });
  std::vector<uint16_t> x = normalRows(AneProjection::kMinimumRows);
  for (uint32_t k = 0; k < kHidden; ++k) x[k] = floatToBf16(6.0e4f);
  const MetalBuffer input = chunkRows(backend, x);
  const MetalBuffer output = chunkOutput(backend);
  if (!split.begin()) throw std::runtime_error("ANE projection stopped before its first command");
  CommandGraph graph;
  split.add(graph, 0, input, output, AneProjection::kMinimumRows);
  static_cast<void>(split.commit(graph, {}).wait());
  if (split.finish()) fail("a command whose fp16 output overflowed finished usable");
  if (!split.retired()) fail("an output that is not finite left the split running");
  const std::array<uint32_t, 1> rows{AneProjection::kMinimumRows};
  if (split.takes(rows)) fail("a stopped split takes a command");
  section("faults: a row past fp16's range stops the split and its command's results are unusable");
}

void refusals(MetalBackend &backend, const std::vector<Layer> &layers) {
  std::vector<const Projection *> one{&layers[0].projection};
  if (!AneProjection::unsupported(one)) fail("one layer is taken");
  Projection withLora = layers[1].projection;
  withLora.lora.rank = 8;
  std::vector<const Projection *> lora{&layers[0].projection, &withLora};
  if (!AneProjection::unsupported(lora)) fail("a LoRA update is taken");
  using namespace gguf_reference;
  const std::vector<uint8_t> native = makeNative(Q4K, 512, kHidden, rng);
  const Packed packed = repack(Q4K, native, 512, kHidden, nullptr);
  const Projection q4k(512, kHidden,
                       BlockWeights{{QuantizedSegment::planes(GGUF_FMT_Q4K, 512, kHidden, upload(backend, packed.w0),
                                                              MetalBuffer{}, upload(backend, packed.meta))}});
  std::vector<const Projection *> formats{&q4k, &q4k};
  if (!AneProjection::unsupported(formats)) fail("Q4_K is taken");
  std::vector<const Projection *> shapes{&layers[0].projection, &q4k};
  if (!AneProjection::unsupported(shapes)) fail("projections of two shapes are taken");
  section("refusals: one layer, a LoRA update, Q4_K and two shapes are refused");
}

} // namespace

int main(int argc, char **argv) {
  if (argc != 2) {
    std::cerr << "usage: ane-projection METALLIB\n";
    return 2;
  }
  try {
    MetalBackend backend(argv[1]);
    std::vector<Layer> layers;
    for (uint32_t index = 0; index < kLayers; ++index) layers.push_back(layer(backend));
    std::vector<const Projection *> projections;
    for (const Layer &l : layers) projections.push_back(&l.projection);
    if (const char *reason = AneProjection::unsupported(projections)) throw std::runtime_error(reason);
    AneProjection split(backend, projections, [] { return false; });
    if (split.allocatedBytes() > AneProjection::plannedBytes(kHidden, kOutputs))
      fail("Metal allocated more than plannedBytes");
    const Linear linear(backend.capabilities(), Int8Activations::Off, StepKind::Prefill);
    chunks(backend, split, layers, linear);
    command(backend, split);
    pipelined(backend, split);
    refusals(backend, layers);
    overflow(backend, layers);
  } catch (const std::exception &error) {
    std::cout << "FAIL " << error.what() << '\n';
    return 1;
  }
  if (failures) {
    std::cout << failures << " failures\n";
    return 1;
  }
  std::cout << "ane-projection: all checks passed\n";
  return 0;
}
