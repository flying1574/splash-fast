# Local M4 Air decode-profile attribution

First per-dispatch GPU attribution on the 10-core M4 Air with the QAT 5.2-bit MLX
Qwen4 model and RadixArk DFlash2:

- `splash-fork` `local/m4-air-tuning`, CI-built Metal libraries
- `decode-profile build/splash.metallib <resolved model>`
- `--kv-format nvfp4 --answer-tokens 256 --widths 1 --cycles 4
  --expert-memory auto --ple-memory auto`
- 8K prompt: full prefill attribution enabled.
- 32K/64K prompt: `--attribute-prefill off` (skips only the extra attributed
  prefill replay; measured fused prefill still ran)

## Fused B1 cycles

| Prompt | Median fused cycle | Mean fused | Tokens/cycle | Wall ms/token | Attributed sum (1262 dispatches/cycle) |
|---:|---:|---:|---:|---:|---:|
| 8K | 75.61 ms | 77.22 ms | 3.00 | 25.78 | 137.88 ms |
| 32K | 168.71 ms | 144.70 ms | 2.50 | 57.93 | 147.13 ms |
| 64K | 84.74 ms | 73.66 ms | 3.00 | 24.60 | 164.40 ms |

Individual fused cycles were noisy (8K: 56.49, 75.61, 70.43, 106.36 ms; 32K:
67.53, 185.24, 157.31, 168.71 ms; 64K: 61.82, 53.61, 84.74, 94.45 ms). The
expert store starts cold for each profile run (6,406-7,005 of 10,240 slots
resident), unlike the warmed persistent server, so `moe_expert_load` and total
cycle figures are not directly comparable to a long warmed serving run.

The attributed replay splits each cycle into 1262 separate commands, adding
per-command GPU scheduling time; absolute per-kernel microseconds are therefore
biased upward and `--census on` is needed for exact in-command kernel timing.

## Decode per-pipeline attribution

GPU ms/cycle (share of the attributed cycle total). `count` is dispatches per
cycle for the 8K run; the count pattern was the same at 32K/64K.

| Pipeline | count/cycle | 8K | 32K | 64K |
|---|---:|---:|---:|---:|
| `moe_expert_gguf_m8_gate_up` | 80 | 30.39 (22.0%) | 39.82 (27.1%) | 36.12 (22.0%) |
| `moe_expert_gguf_m8_down` | 80 | 35.85 (26.0%) | 24.50 (16.7%) | 25.26 (15.4%) |
| `moe_expert_load` | 40 | 16.64 (12.1%) | 21.53 (14.6%) | 40.29 (24.5%) |
| `gguf_decode_sg_fused_l1` | 40 | 13.04 (9.5%) | 13.45 (9.1%) | 14.79 (9.0%) |
| `gguf_decode_sg_af8g64_l1_a_f32` | 3 | 8.15 (5.9%) | 7.99 (5.4%) | 8.44 (5.1%) |
| `gguf_decode_sg_af8g64_l1_a` | 164 | 8.02 (5.8%) | 8.56 (5.8%) | 9.26 (5.6%) |
| `gguf_decode_sg_af6g64_l1_a` | 40 | 5.64 (4.1%) | 6.04 (4.1%) | 6.09 (3.7%) |
| `attention_nvfp4_sparse_halves_kv2_g8_vt` | 10 | 3.45 (2.5%) | 5.21 (3.5%) | 4.90 (3.0%) |
| `verify_gdn_fused_table16_vh32_f32` | 30 | 2.32 (1.7%) | 3.75 (2.6%) | 2.93 (1.8%) |
| `gguf_float_bf16_f32` | 79 | 2.30 (1.7%) | 2.30 (1.6%) | 2.22 (1.4%) |
| `gguf_decode_sg_af4g64_l1_a` | 37 | 2.14 (1.6%) | 2.04 (1.4%) | 1.93 (1.2%) |
| `hyper_connection_combine_norm_streams1_2048` | 79 | 1.84 (1.3%) | 1.75 (1.2%) | 1.79 (1.1%) |
| `moe_route_select_f32` | 79 | 1.57 (1.1%) | 1.52 (1.0%) | 1.25 (0.8%) |
| `block_indexer_score_tree` | 10 | 0.34 (0.2%) | 0.67 (0.5%) | 1.42 (0.9%) |
| `draft_attention_bf16_split_q16kv2_causal` | 5 | 0.41 (0.3%) | 0.40 (0.3%) | 0.42 (0.3%) |

Category totals from the same attribution:

| Category | 8K | 32K | 64K |
|---|---:|---:|---:|
| MoE expert GEMM | 48.0% | 43.7% | 37.3% |
| Dense/GGUF linear | 29.8% | 29.0% | 27.1% |
| Expert SSD load | 12.1% | 14.6% | 24.5% |
| Attention/QSA | 2.8% | 4.2% | 3.4% |
| GDN | 1.7% | 2.6% | 1.8% |
| Hyper-connection/Norm | 2.6% | 2.3% | 2.7% |
| Indexer | 0.5% | 1.1% | 1.1% |
| Draft/DFlash | 0.6% | 0.6% | 0.5% |
| PLE/ngram | 0.1% | 0.1% | 0.1% |
| Other | 1.8% | 1.9% | 1.5% |

## 8K prefill attribution (25.72 s attributed / 19.56 s fused)

| Pipeline | GPU ms | Share |
|---|---:|---:|
| `gguf_prefill_af6g64_a` | 6964.86 | 27.1% |
| `moe_expert_gguf_m32_gate_up` | 5676.89 | 22.1% |
| `moe_expert_gguf_m32_down` | 3554.77 | 13.8% |
| `moe_expert_load` | 3088.83 | 12.0% |
| `attention_nvfp4_sparse_kv2_g8_vt` | 1759.18 | 6.8% |
| `gguf_prefill_af8g64_a` | 1134.23 | 4.4% |
| `gguf_prefill_u` | 953.54 | 3.7% |
| `prefill_gdn_scan_vh32` | 660.75 | 2.6% |
| `hyper_connection_combine_norm_loaded_2048` | 570.07 | 2.2% |
| `gguf_float_bf16_f32` | 351.37 | 1.4% |

32K and 64K fused prefill times were 91.07 s and 210.21 s respectively; their
per-pipeline prefill replay was not repeated in this pass to avoid another
full prefill replay.

## Practical target

MoE expert GEMM and dense/GGUF linear kernels account for roughly 64-78% of the
attributed decode work, while attention/GDN/draft/PLE are all small. The next
useful step is `--census on` on the top MoE/linear pipelines to remove the
per-command attribution bias, then prototype a same-order kernel/dispatch
fusion on the winning pipeline and verify bitwise/contract equivalence.
