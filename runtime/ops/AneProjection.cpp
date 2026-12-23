#include "ops/AneProjection.hpp"
#include "StderrLine.hpp"
#include "Supervision.hpp"
#include "metal/abi/AneProjection.h"
#include "metal/abi/QuantFormat.h"
#include "ops/BufferExtent.hpp"

#include <unistd.h>

#include <algorithm>
#include <chrono>
#include <stdexcept>
#include <string>
#include <utility>

namespace splash::ops {
namespace {

using Element = ane::Surface::Element;

// As AneFfn's (ops/AneFfn.cpp): how long an evaluation may run once the GPU
// raised its `ready`, and how long the service may take to compile and load
// the program.
constexpr auto kHandoffBound = std::chrono::seconds(2);
static_assert(kHandoffBound < supervision::kGpuWaitLimit);
constexpr auto kProgramLimit = std::chrono::seconds(210);

std::vector<uint32_t> functionRows() {
  std::vector<uint32_t> rows;
  for (uint32_t r = AneProjection::kMinimumRows; r <= AneProjection::kMaximumRows; r += AneProjection::kProgramStep)
    rows.push_back(r);
  return rows;
}

std::string functionName(uint32_t rows) { return "gdn_in_" + std::to_string(rows); }

std::string dims(uint64_t rows, uint64_t width) {
  return "[1, 1, " + std::to_string(rows) + ", " + std::to_string(width) + "]";
}
std::string tensor(const char *type, uint64_t rows, uint64_t width) {
  return std::string("tensor<") + type + ", " + dims(rows, width) + ">";
}

// W8A16 over Q8_0's own codes and group scales: w[n, k] = code[n, k] *
// scale[n, k / 32], y[n, t] = sum_k w[n, k] x[k, t], fp16. Its inputs are x,
// w, g in that order.
std::string function(const ane::Surface &input, const ane::Surface &codes, const ane::Surface &scales,
                     const ane::Surface &output, uint32_t hidden, uint32_t width, uint32_t rows) {
  std::string body;
  const auto line = [&](const std::string &text) { body += "        " + text + ";\n"; };
  const uint32_t groups = hidden / ANE_PROJECTION_GROUP;
  const std::string n = std::to_string(width), g = std::to_string(groups);
  const std::string params = input.bufferType(hidden, rows) + " x, " + codes.bufferType(width, hidden) + " w, " +
                             scales.bufferType(width, groups) + " g";
  line(tensor("fp16", hidden, rows) + " x_d = tensor_buffer_to_tensor<ios17>(input = x)");
  line(tensor("int8", width, hidden) + " w_t = tensor_buffer_to_tensor<ios17>(input = w)");
  line(tensor("fp16", width, groups) + " g_t = tensor_buffer_to_tensor<ios17>(input = g)");
  line(tensor("fp16", width, hidden) + " w_c = dequantize(input = w_t, scale = fp16(1))");
  line("tensor<fp16, [1, " + n + ", " + g + ", 32]> w_r = reshape(x = w_c, shape = tensor<int32, [4]>([1, " + n +
       ", " + g + ", 32]))");
  line("tensor<fp16, [1, " + n + ", " + g + ", 1]> g_r = reshape(x = g_t, shape = tensor<int32, [4]>([1, " + n + ", " +
       g + ", 1]))");
  line("tensor<fp16, [1, " + n + ", " + g + ", 32]> w_s = mul(x = w_r, y = g_r)");
  line(tensor("fp16", width, hidden) + " w_d = reshape(x = w_s, shape = tensor<int32, [4]>(" + dims(width, hidden) +
       "))");
  line(tensor("fp16", width, rows) +
       " m = matmul(transpose_x = bool(false), transpose_y = bool(false), x = w_d, y = x_d)");
  line(output.bufferType(width, rows) + " y = tensor_to_tensor_buffer<ios17>(input = m, interleave_factors = "
       "tensor<uint8, [4]>([1, 1, 1, 1]), strides = tensor<int64, [4]>(" + output.strides(width) + "))");
  return "    func " + functionName(rows) + "<ios18>(" + params + ") {\n" + body + "    } -> (y);\n";
}

// The output rows a projection's segments hold, which run on the ANE: the
// columns past them are the GPU projection's padding.
uint32_t segmentRows(const Projection &projection) {
  uint32_t rows = 0;
  for (const QuantizedSegment &segment : projection.blocks().segments) rows += segment.outputSize;
  return rows;
}

uint64_t pageBytes() { return static_cast<uint64_t>(getpagesize()); }

} // namespace

const char *AneProjection::unsupported(std::span<const Projection *const> projections) {
  if (projections.size() < 2) return "the Neural Engine's input projections need two GDN layers or more";
  const Projection &first = *projections.front();
  if (first.inputSize % ANE_PROJECTION_TILE || first.inputSize % ANE_PROJECTION_GROUP)
    return "the GDN input projections' inputs are not whole tiles";
  for (const Projection *projection : projections) {
    if (projection->lora) return "the Neural Engine's input projections do not apply LoRA updates";
    if (projection->rotation || projection->planeInputs())
      return "the Neural Engine's input projections need unrotated projections of their own inputs";
    if (projection->outputSize != first.outputSize || projection->inputSize != first.inputSize ||
        segmentRows(*projection) != segmentRows(first))
      return "the GDN input projections differ in shape";
    for (const QuantizedSegment &segment : projection->blocks().segments)
      if (segment.layout != QuantizedSegment::Layout::Planes || segment.kernelFormat() != GGUF_FMT_Q80 ||
          segment.outputSize % QUANT_TILE_ROWS)
        return "the Neural Engine's input projections need Q8_0 planes of whole plane tiles";
  }
  return nullptr;
}

uint64_t AneProjection::plannedBytes(uint32_t hidden, uint32_t width) {
  return ane::Surface::bytes(hidden, kMaximumRows, Element::Float16) +
         ane::Surface::bytes(width, kMaximumRows, Element::Float16) +
         2 * (ane::Surface::bytes(width, hidden, Element::Int8) +
              ane::Surface::bytes(width, hidden / ANE_PROJECTION_GROUP, Element::Float16)) +
         pageBytes();
}

AneProjection::AneProjection(metal::MetalBackend &backend, std::span<const Projection *const> projections,
                             std::function<bool()> interrupted)
    : backend_(backend), handoff_(backend, kHandoffBound) {
  if (const char *reason = unsupported(projections)) throw std::invalid_argument(reason);
  hidden_ = projections.front()->inputSize;
  width_ = segmentRows(*projections.front());
  rowWidth_ = projections.front()->outputSize;
  for (const Projection *projection : projections) {
    std::vector<Segment> &layer = layers_.emplace_back();
    for (const QuantizedSegment &segment : projection->blocks().segments)
      layer.push_back({segment.plane0, segment.meta, segment.outputSize, segment.columnOffset});
  }
  const auto surface = [&](uint32_t rows, uint32_t width, Element element) {
    ane::Surface made = ane::Surface::create(backend_, rows, width, element);
    allocatedBytes_ += made.buffer.allocatedBytes();
    return made;
  };
  input_ = surface(hidden_, kMaximumRows, Element::Float16);
  output_ = surface(width_, kMaximumRows, Element::Float16);
  for (uint32_t set = 0; set < 2; ++set) {
    codes_[set] = surface(width_, hidden_, Element::Int8);
    scales_[set] = surface(width_, hidden_ / ANE_PROJECTION_GROUP, Element::Float16);
  }
  status_ = backend_.allocateBuffer(pageBytes(), metal::BufferStorage::Shared, "ane projection status");
  allocatedBytes_ += status_.allocatedBytes();
  *static_cast<uint32_t *>(status_.contents()) = 0;

  functionRows_ = functionRows();
  std::string text = "program(1.3)\n{\n";
  for (const uint32_t rows : functionRows_) text += function(input_, codes_[0], scales_[0], output_, hidden_, width_, rows);
  program_ = std::make_unique<ane::Program>(text + "}\n", std::span<const uint8_t>{},
                                            ane::Program::Limits{kProgramLimit, std::move(interrupted)});
  for (const uint32_t rows : functionRows_) {
    const uint32_t procedure = program_->procedure(functionName(rows));
    // bind() takes the surfaces in the order inputs() names them.
    const auto bound = [&](uint32_t set) {
      std::vector<ane::Surface> surfaces;
      for (const std::string &name : program_->inputs(procedure)) {
        if (name == "x") surfaces.push_back(input_);
        else if (name == "w") surfaces.push_back(codes_[set]);
        else if (name == "g") surfaces.push_back(scales_[set]);
        else throw std::logic_error("ANE projection program has an unknown input " + name);
      }
      return program_->bind(procedure, surfaces, output_);
    };
    bindings_.push_back({bound(0), bound(1)});
  }
}

bool AneProjection::takes(std::span<const uint32_t> rows) const {
  if (handoff_.retired()) return false;
  const auto chunks = static_cast<uint64_t>(std::ranges::count_if(rows, takesChunk));
  return chunks && chunks * layers_.size() <= kMostInFlight;
}

bool AneProjection::begin() {
  // A command committed but never finished failed on the GPU, and the
  // evaluations it queued with it.
  if (std::exchange(unfinished_, false)) {
    handoff_.cancel("a command it split did not finish");
    warnStopped();
  }
  jobs_.clear();
  current_.reset();
  staged_.reset();
  pending_.reset();
  overlapped_ = false;
  return !handoff_.retired();
}

// Layer `layer`'s Q8_0 codes and group scales into weight set layer & 1, each
// segment's rows after the segments before it.
void AneProjection::addWeights(metal::CommandGraph &graph, uint32_t layer) const {
  const uint32_t set = layer & 1, groups = hidden_ / ANE_PROJECTION_GROUP;
  uint32_t destination = 0;
  for (const Segment &segment : layers_.at(layer)) {
    const uint32_t threads = segment.rows * groups;
    graph.add("ane_projection_weights", {segment.plane0, segment.meta, codes_[set].buffer, scales_[set].buffer},
              AneProjectionWeightParams{groups, segment.rows, destination, codes_[set].strideBytes,
                                        scales_[set].strideBytes / uint32_t{sizeof(_Float16)}},
              {(threads + ANE_PROJECTION_WEIGHT_THREADS - 1) / ANE_PROJECTION_WEIGHT_THREADS, 1, 1},
              {ANE_PROJECTION_WEIGHT_THREADS, 1, 1});
    destination += segment.rows;
  }
}

void AneProjection::add(metal::CommandGraph &graph, uint32_t layer, const metal::MetalBuffer &normalized,
                        const metal::MetalBuffer &output, uint32_t rows) {
  submit(graph, layer, normalized, rows);
  collect(graph, output);
}

// A chunk's layer: the chunk's rows packed for the ANE and the event raised
// for its evaluation (submit), then the wait for it and the output unpacked
// (collect). The command's first layer's weights stage before its first
// chunk's packing; each layer's first chunk, once it raised the event, stages
// the next layer's into the other set while the ANE runs, so the GPU's copy
// overlaps the evaluation. That set was last read by the evaluations of the
// layer before this one, whose waits the GPU met before it reaches the copy:
// a layer's chunks are all collected before the next layer's first submits.
void AneProjection::submit(metal::CommandGraph &graph, uint32_t layer, const metal::MetalBuffer &normalized,
                           uint32_t rows) {
  if (pending_) throw std::logic_error("ANE projection submits a chunk while another is not collected");
  if (!takesChunk(rows)) throw std::invalid_argument("ANE projection does not take a chunk of these rows");
  if (layer >= layers_.size()) throw std::invalid_argument("ANE projection has no such GDN layer");
  requireBytes(normalized, uint64_t{rows} * hidden_ * sizeof(uint16_t), "ANE projection input");
  const bool first = current_ != layer;
  if (first) {
    if (current_ && *current_ + 1 != layer)
      throw std::logic_error("ANE projection adds GDN layer " + std::to_string(layer) + " out of order");
    if (staged_ != layer) addWeights(graph, layer);
    staged_ = layer;
    current_ = layer;
  }
  const auto found = std::ranges::find_if(functionRows_, [&](uint32_t r) { return r >= rows; });
  const auto function = static_cast<uint32_t>(found - functionRows_.begin());
  const uint32_t tiles = (rows + ANE_PROJECTION_TILE - 1) / ANE_PROJECTION_TILE;
  graph.add("ane_projection_input", {normalized, input_.buffer},
            AneProjectionInputParams{hidden_, input_.strideBytes / uint32_t{sizeof(_Float16)}, rows},
            {tiles, hidden_ / ANE_PROJECTION_TILE, 1}, {ANE_PROJECTION_TILE, ANE_PROJECTION_TILE_ROWS, 1});
  const uint64_t ready = handoff_.next();
  graph.signal(handoff_.event(), ready);
  if (first && layer + 1 < layers_.size()) {
    addWeights(graph, layer + 1);
    staged_ = layer + 1;
  }
  const uint64_t done = handoff_.next();
  pending_ = Pending{{function, layer & 1, ready, done}, rows, graph.dispatches().size()};
}

void AneProjection::collect(metal::CommandGraph &graph, const metal::MetalBuffer &output) {
  if (!pending_) throw std::logic_error("ANE projection collects with no chunk submitted");
  const Pending pending = *std::exchange(pending_, std::nullopt);
  if (graph.dispatches().size() > pending.encodedAt) overlapped_ = true;
  const uint32_t rows = pending.rows;
  requireBytes(output, uint64_t{rows} * rowWidth_ * sizeof(uint16_t), "ANE projection output");
  graph.wait(handoff_.event(), pending.job.done);
  jobs_.push_back(pending.job);
  const uint32_t tiles = (rows + ANE_PROJECTION_TILE - 1) / ANE_PROJECTION_TILE;
  graph.add("ane_projection_output", {output_.buffer, output, status_},
            AneProjectionOutputParams{width_, output_.strideBytes / uint32_t{sizeof(_Float16)}, rows, rowWidth_},
            {tiles, (rowWidth_ + ANE_PROJECTION_TILE - 1) / ANE_PROJECTION_TILE, 1},
            {ANE_PROJECTION_TILE, ANE_PROJECTION_TILE_ROWS, 1});
}

metal::CommandTicket AneProjection::commit(const metal::CommandGraph &graph, metal::CommandCompletion completion) {
  if (pending_) throw std::logic_error("ANE projection commits a command whose last chunk is not collected");
  if (jobs_.size() > kMostInFlight)
    throw std::logic_error("ANE projection command queues " + std::to_string(jobs_.size()) +
                           " evaluations, more than the Neural Engine holds in flight");
  const std::vector<Job> jobs = std::exchange(jobs_, {});
  unfinished_ = !jobs.empty();
  committedEvaluations_ = static_cast<uint32_t>(jobs.size());
  committedOverlapped_ = std::exchange(overlapped_, false);
  metal::CommandTicket ticket;
  try {
    ticket = backend_.submitCommandAsync(graph.command(), std::move(completion));
  } catch (...) {
    if (std::exchange(unfinished_, false)) {
      handoff_.cancel("its Metal command was not submitted");
      warnStopped();
    }
    throw;
  }
  for (const Job &job : jobs) queue(job);
  return ticket;
}

void AneProjection::queue(const Job &job) {
  const ane::Program::Binding &binding = bindings_.at(job.function).at(job.set);
  handoff_.queue(job.ready, job.done,
                 [&](const metal::SharedEvent &event, uint64_t wait, uint64_t signal, ane::Handoff::Report report) {
                   program_->enqueue(binding, event, wait, signal, std::move(report));
                 });
}

bool AneProjection::finish() {
  unfinished_ = false;
  std::optional<ane::Handoff::Ran> ran = handoff_.finish();
  if (std::exchange(*static_cast<uint32_t *>(status_.contents()), 0u) && ran) {
    handoff_.retire("the Neural Engine's projection output was not finite");
    ran.reset();
  }
  if (!ran) {
    warnStopped();
    return false;
  }
  if (committedEvaluations_) {
    ++served_.commands;
    served_.evaluations += committedEvaluations_;
    if (committedOverlapped_) ++served_.pipelined;
    served_.milliseconds += std::chrono::duration<double, std::milli>(ran->total).count();
  }
  committedEvaluations_ = 0;
  return true;
}

void AneProjection::warnStopped() {
  if (std::exchange(warned_, true)) return;
  logWarning("Neural Engine GDN input projections stopped (", handoff_.reason(),
             "); the GPU runs them alone until the engine restarts.");
}

} // namespace splash::ops
