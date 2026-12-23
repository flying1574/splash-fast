#pragma once

// Parameter layouts and constants of the GPU side of a mixer's input
// projection on the Neural Engine (ops/AneProjection.cpp).
#ifdef __METAL_VERSION__
#include <metal_stdlib>
#else
#include <stdint.h>
#endif

// ane_projection_input and ane_projection_output: tiles of
// ANE_PROJECTION_TILE rows by ANE_PROJECTION_TILE channels,
// ANE_PROJECTION_TILE x ANE_PROJECTION_TILE_ROWS threads each.
#define ANE_PROJECTION_TILE 32u
#define ANE_PROJECTION_TILE_ROWS 8u
// ane_projection_weights: one thread per group of 32 inputs of a row,
// ANE_PROJECTION_WEIGHT_THREADS threads a threadgroup.
#define ANE_PROJECTION_WEIGHT_THREADS 256u
// Q8_0's group, which the ANE's weights keep: 32 int8 codes under one fp16
// scale.
#define ANE_PROJECTION_GROUP 32u

// bf16 rows [rows][hidden] as the ANE's channel-major fp16 input
// [hidden][stride halves]; rows past `rows` of the input's last tile read 0.
struct AneProjectionInputParams {
  uint32_t hidden;
  uint32_t stride;
  uint32_t rows;
};

// A Q8_0 image tensor's `rows` rows of `groups` groups of 32 inputs as the
// ANE's int8 codes, rows [destination, destination + rows) of
// [N][code_stride bytes], and their fp16 group scales, rows of
// [N][scale_stride halves].
struct AneProjectionWeightParams {
  uint32_t groups;
  uint32_t rows;
  uint32_t destination;
  uint32_t code_stride;
  uint32_t scale_stride;
};

// The ANE's channel-major fp16 output [width][stride halves] as bf16 rows
// [rows][row_width], whose columns past `width` (the projection's padding)
// take 0, setting a status word if a value of the rows is not finite.
struct AneProjectionOutputParams {
  uint32_t width;
  uint32_t stride;
  uint32_t rows;
  uint32_t row_width;
};

static_assert(sizeof(AneProjectionInputParams) == 12, "ANE projection input parameters are 12 bytes");
static_assert(sizeof(AneProjectionWeightParams) == 20, "ANE projection weight parameters are 20 bytes");
static_assert(sizeof(AneProjectionOutputParams) == 16, "ANE projection output parameters are 16 bytes");
