#include "metal/abi/KernelABI.h"
#include "metal/abi/AneProjection.h"
#include "metal/kernels/common/quant_formats.h"

// The GPU side of a mixer's input projection on the Neural Engine
// (ops/AneProjection.cpp). The ANE multiplies Q8_0's own codes and group
// scales, so its weights are the GPU's exactly; only its fp16 activations and
// accumulation differ from the GPU's tiles.

// ANE_PROJECTION_TILE x ANE_PROJECTION_TILE tiles of rows x channels: bf16
// rows [rows][hidden] into the ANE's channel-major fp16 input at its stride.
kernel void ane_projection_input(device const bfloat *input [[buffer(0)]],
                                 device half *packed [[buffer(1)]],
                                 constant AneProjectionInputParams &params [[buffer(2)]],
                                 uint2 tile [[threadgroup_position_in_grid]],
                                 uint2 position [[thread_position_in_threadgroup]]) {
  threadgroup half staged[ANE_PROJECTION_TILE][ANE_PROJECTION_TILE + 1];
  const uint row = tile.x * ANE_PROJECTION_TILE, channel = tile.y * ANE_PROJECTION_TILE;
  for (uint j = position.y; j < ANE_PROJECTION_TILE; j += ANE_PROJECTION_TILE_ROWS) {
    const uint r = row + j;
    staged[j][position.x] = r < params.rows ? half(float(input[r * params.hidden + channel + position.x])) : half(0);
  }
  threadgroup_barrier(mem_flags::mem_threadgroup);
  for (uint j = position.y; j < ANE_PROJECTION_TILE; j += ANE_PROJECTION_TILE_ROWS)
    packed[(channel + j) * params.stride + row + position.x] = staged[position.x][j];
}

// One thread per group of 32 inputs of a weight row: the Q8_0 group's 32
// codes in input order and its scale. Q8_0's planes hold a group's codes in
// lane-owned chunk order (metal/abi/QuantFormat.h): chunk c, bytes 8c..8c+7,
// holds elements 4c..4c+3, then 16+4c..16+4c+3.
kernel void ane_projection_weights(device const uchar *plane0 [[buffer(0)]],
                                   device const uchar *meta [[buffer(1)]],
                                   device char *codes [[buffer(2)]],
                                   device half *scales [[buffer(3)]],
                                   constant AneProjectionWeightParams &params [[buffer(4)]],
                                   uint index [[thread_position_in_grid]]) {
  const uint row = index / params.groups, group = index % params.groups;
  if (row >= params.rows) return;
  const ulong unit = quant_tile_index(row, group, params.groups);
  device const uchar *p0 = plane0 + unit * FmtQ80::P0;
  device char *out = codes + ulong(params.destination + row) * params.code_stride + group * ANE_PROJECTION_GROUP;
  for (uint c = 0; c < 4; ++c) {
    *((device char4 *)(out + 4 * c)) = as_type<char4>(*((device const uint *)(p0 + 8 * c)));
    *((device char4 *)(out + 16 + 4 * c)) = as_type<char4>(*((device const uint *)(p0 + 8 * c + 4)));
  }
  scales[ulong(params.destination + row) * params.scale_stride + group] =
      as_type<half>(*((device const ushort *)(meta + unit * FmtQ80::MetaBytes)));
}

// Whether `value` is an infinity or a NaN, by its exponent bits: fast math
// may fold isfinite() to true.
inline bool ane_projection_not_finite(half value) { return (as_type<ushort>(value) & 0x7c00) == 0x7c00; }

// ANE_PROJECTION_TILE x ANE_PROJECTION_TILE tiles of rows x columns: the
// ANE's channel-major fp16 output into bf16 rows [rows][row_width], as the
// GPU's projection writes them, its padding columns 0. A value of a row of
// the chunk that is not finite sets `status`, which the host reads once the
// command completes.
kernel void ane_projection_output(device const half *partial [[buffer(0)]],
                                  device bfloat *output [[buffer(1)]],
                                  device atomic_uint *status [[buffer(2)]],
                                  constant AneProjectionOutputParams &params [[buffer(3)]],
                                  uint2 tile [[threadgroup_position_in_grid]],
                                  uint2 position [[thread_position_in_threadgroup]]) {
  threadgroup half staged[ANE_PROJECTION_TILE][ANE_PROJECTION_TILE + 1];
  const uint row = tile.x * ANE_PROJECTION_TILE, column = tile.y * ANE_PROJECTION_TILE;
  bool finite = true;
  for (uint j = position.y; j < ANE_PROJECTION_TILE; j += ANE_PROJECTION_TILE_ROWS) {
    const uint c = column + j;
    const half value = c < params.width ? partial[c * params.stride + row + position.x] : half(0);
    finite &= !(row + position.x < params.rows && ane_projection_not_finite(value));
    staged[j][position.x] = value;
  }
  if (!finite) atomic_store_explicit(status, 1u, memory_order_relaxed);
  threadgroup_barrier(mem_flags::mem_threadgroup);
  for (uint j = position.y; j < ANE_PROJECTION_TILE; j += ANE_PROJECTION_TILE_ROWS) {
    const uint r = row + j, c = column + position.x;
    if (r < params.rows && c < params.row_width) output[r * params.row_width + c] = bfloat(float(staged[position.x][j]));
  }
}
