#pragma once

#include "ane/Handoff.hpp"
#include "ane/Program.hpp"
#include "metal/CommandGraph.hpp"
#include "ops/Weights.hpp"

#include <array>
#include <cstdint>
#include <functional>
#include <memory>
#include <optional>
#include <span>
#include <string>
#include <vector>

namespace splash::ops {

// The input projections of a prefill command's GDN mixers on the Neural
// Engine, one layer after another while the GPU waits (Splash-fast's M4 Air
// ANE port, stage P1: docs/zh-CN/ane-prefill-design.md of the benchmark
// repository). A layer's normalized rows are packed fp16 channel-major for the
// ANE, the ANE multiplies them by the layer's Q8_0 codes and group scales,
// which the GPU copies one layer ahead into double-buffered surfaces while the
// ANE runs the layer before, and the GPU unpacks the ANE's fp16 output into
// the bf16 rows the GDN reads. The ANE's weights are Q8_0's exactly; its fp16
// activations and accumulation differ from the GPU's tiles by about 3e-4 of
// the output's RMS (M4, macOS 27.2.1).
//
// A command takes it when each of its chunks holds kMinimumRows to
// kMaximumRows rows and it queues no more evaluations than the Neural Engine
// holds in flight. A shared event orders each evaluation between the GPU's
// packing of its inputs and its unpacking of the output (ane::Handoff). Any
// failure of the ANE's work, an output that is not finite included, stops it
// for the life of the process: finish() then reports the command's results
// unusable, and the caller runs the command again on the GPU alone, as every
// later command runs.
//
// Stage P3 pipelines a layer's chunks (pipelined(), SPLASH_ANE_GDN_PIPELINE=1):
// a chunk's evaluation is submitted before the GPU's work that comes before
// its output is collected, so that the ANE runs it beside that work. One
// evaluation is in flight at a time, on the one input and output surface: a
// chunk is submitted after the chunk before it was collected.
class AneProjection final {
public:
  // A chunk runs on the smallest of the program's functions that holds it,
  // one every kProgramStep rows from kMinimumRows to the prefill budget: 13
  // functions, which Apple9's ANE compiler takes (it refuses 22).
  static constexpr uint32_t kProgramStep = 128, kMinimumRows = 512, kMaximumRows = 2048;
  // The most evaluations the ANE's client holds in flight for a program,
  // which a command queues all of as the GPU starts it (AneFfn::kMostInFlight).
  static constexpr uint32_t kMostInFlight = 127;
  // What the ANE's service holds beside the surfaces for the loaded program,
  // its largest function's intermediate values: 125-134 MiB measured for a
  // 12,352 x 2,048 W8A16 projection of 2,048 rows on an M4. Outside Metal, so
  // the engine's plan sets it aside beside plannedBytes().
  static constexpr uint64_t kServiceBytes = 136ull << 20;

  // Why the projections cannot run on the Neural Engine, or null when they
  // can: two or more layers' unrotated projections of one shape without LoRA
  // updates, each of Q8_0 segments of whole plane tiles.
  [[nodiscard]] static const char *unsupported(std::span<const Projection *const> projections);
  // The Metal memory of the split of projections of `hidden` inputs and at
  // most `width` outputs.
  [[nodiscard]] static uint64_t plannedBytes(uint32_t hidden, uint32_t width);

  // Compiles and loads the program; the wait for the ANE's service ends with
  // ane::Interrupted once `interrupted` returns true. Throws
  // std::invalid_argument for projections unsupported() refuses.
  AneProjection(metal::MetalBackend &backend, std::span<const Projection *const> projections,
                std::function<bool()> interrupted);
  AneProjection(const AneProjection &) = delete;
  AneProjection &operator=(const AneProjection &) = delete;

  // What Metal allocated for the split, which plannedBytes() bounds.
  [[nodiscard]] uint64_t allocatedBytes() const noexcept { return allocatedBytes_; }
  [[nodiscard]] uint32_t layers() const noexcept { return static_cast<uint32_t>(layers_.size()); }
  // Whether a chunk of `rows` rows runs its GDN input projections on the
  // Neural Engine: kMinimumRows to kMaximumRows; a smaller one runs them on
  // the GPU, as an evaluation costs the ANE its function's rows.
  [[nodiscard]] static constexpr bool takesChunk(uint32_t rows) noexcept {
    return rows >= kMinimumRows && rows <= kMaximumRows;
  }
  // Whether a command of chunks of `rows` rows, each, runs the GDN input
  // projections of those it takes (takesChunk) on the Neural Engine: one or
  // more, whose evaluations the ANE holds in flight. False once it stopped.
  [[nodiscard]] bool takes(std::span<const uint32_t> rows) const;
  [[nodiscard]] bool retired() const { return handoff_.retired(); }
  [[nodiscard]] std::string reason() const { return handoff_.reason(); }
  // Whether the target pipelines a layer's chunks through submit() and
  // collect() (stage P3) rather than adding each chunk's projection whole.
  void setPipelined(bool pipelined) noexcept { pipelined_ = pipelined; }
  [[nodiscard]] bool pipelined() const noexcept { return pipelined_; }

  // The commands finish() found on the ANE since the split was built, their
  // evaluations, and the Neural Engine's milliseconds over them.
  // Of them, `pipelined` commands ran stage P3's order: a chunk submitted
  // with GPU work encoded between it and the collection before it.
  struct Served final {
    uint64_t commands = 0, evaluations = 0, pipelined = 0;
    double milliseconds = 0.0;
  };
  [[nodiscard]] const Served &served() const noexcept { return served_; }

  // Starts encoding a command; false once the split stopped.
  bool begin();
  // GDN layer `layer`'s input projection of a chunk of `rows` rows it takes
  // (takesChunk), after begin():
  // output[rows][outputSize] = normalized[rows][hidden] x W^T, bf16,
  // as the GPU's projection writes it. The command's chunks add each layer in
  // turn, from its first. add() is submit() then collect().
  void add(metal::CommandGraph &graph, uint32_t layer, const metal::MetalBuffer &normalized,
           const metal::MetalBuffer &output, uint32_t rows);
  // The chunk's rows packed for the ANE and its evaluation started once the
  // GPU reaches it; a layer's first chunk then stages the next layer's
  // weights while the ANE runs. Throws std::logic_error while a submitted
  // chunk is not collected.
  void submit(metal::CommandGraph &graph, uint32_t layer, const metal::MetalBuffer &normalized, uint32_t rows);
  // The GPU's wait for the submitted chunk's evaluation, and its output
  // unpacked into `output`. Throws std::logic_error with no chunk submitted.
  void collect(metal::CommandGraph &graph, const metal::MetalBuffer &output);
  // Submits the command encoded since begin()
  // (MetalBackend::submitCommandAsync), then starts its ANE evaluations. A
  // submission that throws starts none and stops the split before the
  // exception goes on.
  [[nodiscard]] metal::CommandTicket commit(const metal::CommandGraph &graph, metal::CommandCompletion completion);
  // After the command committed last has completed: whether its outputs hold
  // the split's projections, true also for a command it added nothing to.
  // False when its ANE work failed, which stops the split and logs why, once.
  [[nodiscard]] bool finish();

private:
  // A segment of a layer's projection: its Q8_0 planes, rows and first
  // output column.
  struct Segment final {
    metal::MetalBuffer plane0, meta;
    uint32_t rows = 0, column = 0;
  };
  // An evaluation of function `function` on weight set `set`: it starts once
  // the event reaches `ready`, and raises it to `done`.
  struct Job final {
    uint32_t function, set;
    uint64_t ready, done;
  };
  // The chunk submitted and not yet collected: its job, rows, and the
  // command's dispatches once it was submitted (work encoded after them runs
  // beside its evaluation).
  struct Pending final {
    Job job;
    uint32_t rows;
    size_t encodedAt;
  };

  void addWeights(metal::CommandGraph &graph, uint32_t layer) const;
  void queue(const Job &job);
  void warnStopped();

  metal::MetalBackend &backend_;
  // The inputs, the ANE's output channels (the segments' rows) and the rows
  // the GPU's projection writes (its outputSize, padding included).
  uint32_t hidden_ = 0, width_ = 0, rowWidth_ = 0;
  std::vector<std::vector<Segment>> layers_;
  // The ANE's fp16 input [hidden][kMaximumRows], its fp16 output
  // [width][kMaximumRows], and two sets of int8 codes [width][hidden] and fp16
  // group scales [width][hidden / 32]; the status word ane_projection_output
  // sets for a value that is not finite.
  ane::Surface input_, output_;
  std::array<ane::Surface, 2> codes_, scales_;
  metal::MetalBuffer status_;
  std::unique_ptr<ane::Program> program_;
  // By function (kMinimumRows + i * kProgramStep rows), by weight set.
  std::vector<std::array<ane::Program::Binding, 2>> bindings_;
  std::vector<uint32_t> functionRows_;
  // The jobs of the command being encoded, which commit() starts, the layer
  // it added last, and the last layer whose weights it staged.
  std::vector<Job> jobs_;
  std::optional<uint32_t> current_, staged_;
  std::optional<Pending> pending_;
  uint32_t committedEvaluations_ = 0;
  bool unfinished_ = false;
  // Whether the command encoding (committing) ran stage P3's order: GPU work
  // encoded between a chunk's submission and its collection.
  bool overlapped_ = false, committedOverlapped_ = false;
  bool warned_ = false;
  bool pipelined_ = false;
  Served served_;
  uint64_t allocatedBytes_ = 0;
  // Destroyed first: it waits for the evaluations the ANE has not reported.
  ane::Handoff handoff_;
};

} // namespace splash::ops
