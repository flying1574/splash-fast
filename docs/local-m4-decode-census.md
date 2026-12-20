# Local M4 Air decode fused-census results

Same model and configuration as `local-m4-decode-profile.md`: Qwen4 QAT
5.2-bit MLX + DFlash2, `nvfp4` KV, fp32 state, B1, 256 output tokens,
`--attribute off --census on --census-cycles 8`.

`decode-profile --census` captures eight real decode cycles after the timed
warm cycles and times each pipeline inside the same command, avoiding the
per-dispatch command-boundary inflation of attribution replay.

## Cycle-level summary

| Prompt | Timed fused median | tokens/cycle | Captured-cycle median | Sum of pipeline times |
|---:|---:|---:|---:|---:|
| 8K | 75.25 ms | 3.00 | 56.69 ms | 52.96 ms |
| 32K | 156.92 ms | 2.50 | 42.74 ms | 63.18 ms |
| 64K | 75.91 ms | 3.00 | 64.26 ms | 72.95 ms |

Caveats:

- The 32K timed cycles were cold-cache outliers (69/241/157/153 ms), while
  census cycles ran after more experts became resident; 32K captured-cycle
  42.74 ms is not directly comparable to the timed median.
- At 32K/64K some asynchronous expert loads overlap compute, so the sum of
  individual pipeline times can exceed captured cycle time.
  Use shares within the captured composition, not sum vs cycle as a proof of
  overlap.

## Kernel composition

Major per-cycle kernels in microseconds (`count x per-dispatch`):

| Kernel | 8K | 32K | 64K |
|---|---:|---:|---:|
| `moe_expert_gguf_m8_gate_up` | 80 x 112.97 us = 9.037 ms | 80 x 134.16 = 10.733 ms | 80 x 175.04 = 14.003 ms |
| `gguf_decode_sg_fused_l1` | 40 x 217.19 = 8.688 ms | 40 x 219.90 = 8.796 ms | 40 x 236.53 = 9.461 ms |
| `gguf_decode_sg_af8g64_l1_a_f32` (fp32 logits head) | 3 x 2614.83 = 7.845 ms | 3 x 2719.9 = 8.160 ms | 3 x 2740.3 = 8.221 ms |
| `gguf_decode_sg_af8g64_l1_a` | 164 x 30.03 = 4.925 ms | 164 x 30.02 = 4.924 ms | 164 x 32.71 = 5.365 ms |
| `moe_expert_load` | 40 x 116.11 = 4.644 ms | 40 x 275.45 = 11.018 ms | 40 x 295.50 = 11.820 ms |
| `moe_expert_gguf_m8_down` | 80 x 55.88 = 4.471 ms | 80 x 66.55 = 5.324 ms | 80 x 74.73 = 5.978 ms |
| `gguf_decode_sg_af6g64_l1_a` | 40 x 80.97 = 3.239 ms | 40 x 81.07 = 3.243 ms | 40 x 91.08 = 3.643 ms |
| `attention_nvfp4_sparse_halves_kv2_g8_vt` | 10 x 197.23 = 1.972 ms | 10 x 220.4 = 2.204 ms | 10 x 317.5 = 3.175 ms |
| `verify_gdn_fused_table16_vh32_f32` | 30 x 61.55 = 1.846 ms | 30 x 65.43 = 1.963 ms | 30 x 89.23 = 2.677 ms |
| `gguf_decode_sg_af4g64_l1_a` | 37 x 45.03 = 1.666 ms | 37 x 45.08 = 1.668 ms | 37 x 50.62 = 1.873 ms |

Category share of captured kernel time:

| Category | 8K | 32K | 64K |
|---|---:|---:|---:|
| Dense/GGUF (excluding fp32 head) | 38.4% | 32.4% | 30.9% |
| fp32 logits head | 14.8% | 12.9% | 11.3% |
| MoE expert GEMM (m8 gate_up + down) | 25.5% | 25.4% | 27.4% |
| MoE expert load | 8.8% | 17.4% | 16.2% |
| Attention/QSA | 4.8% | 4.5% | 5.5% |
| GDN | 3.5% | 3.1% | 3.7% |
| Indexer | 0.5% | 1.2% | 1.6% |
| Hyper-connection/norm | 1.9% | 1.6% | 1.8% |
| Draft | 0.4% | 0.4% | 0.4% |
| PLE/ngram | 0.2% | 0.2% | 0.2% |

## First kernel target

1. `gguf_decode_sg_af8g64_l1_a_f32`: constant 3 dispatches/cycle, ~8 ms every
   cycle (11-15% of kernel time), independent of prompt size. Confirm whether
   the three dispatches are three verify rows or three vocabulary segments
   before changing the kernel; if they are rows, one multi-row dispatch would
   avoid reading the large logits weights repeatedly. If they are column
   segments, optimize the existing fp32 logits epilogue/tile instead.
2. `moe_expert_gguf_m8_gate_up` + `moe_expert_gguf_m8_down`: together 25-27%,
   and `gate_up` alone is 17-19% at 8K/64K; any reduction holds across context
   lengths.
3. Dense `gguf_decode_sg_*` family is 30-38% and worth following once the
   first target is measured.

## Follow-up: the three fp32 logits dispatches

Debug instrumentation on the 512-token run shows the three
`gguf_decode_sg_af8g64_l1_a_f32` dispatches are not three verify rows or three
shards of one head:

- target head: `rows=8`, `vocab=248320`, 1 dispatch;
- DFlash draft head: `rows=8`, `vocab=96064`, 2 segments, 2 dispatches.

The target head reads about 572 MB of 8-bit affine weights and the draft head
about 221 MB per cycle. At 8K census totals of 7.845 ms (auto/register) and
7.862 ms (staged tile, after forcing 8-bit large projections onto
`gguf_decode_af8g64_m8_a_f32`), this is ~100 GB/s and already near the M4 Air
memory-bandwidth ceiling. Token digests matched (`3bd46f7f94015fbc` on 512,
`68ab70b71bc5f8db` on 8K). A 512-token staged-tile test initially looked
faster, but did not reproduce at 8K; the selection change was reverted.
The 16-row staged tile (`gguf_decode_af8g64_m16_a_f32`) was slower.

Therefore the logits head is bandwidth-saturated rather than dispatch-layout
limited; the first real kernel optimization target should shift to a kernel
whose effective bandwidth/compute efficiency is below the ceiling (MoE
`gate_up`/`down`, dense fused projections, or expert-load overlap), not head
row batching or tile switching.
