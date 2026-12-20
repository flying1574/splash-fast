# Local M4 Air tuning notes

Branch `local/m4-air-tuning` records experiments on a fanless MacBook Air
(M4, 10-core GPU, 32 GB), serving Qwen4-35B-A3B QAT 5.2-bit MLX with
RadixArk DFlash2, Splash 1.8.2, 256K context, 24 GiB budget, `nvfp4` KV and
`--cached-states exact`.

## Profile findings (Splash `/status` + `sample`)

- GPU busy (`model_timing.*.total_gpu_ms / total_wall_ms`) is ~99.8-100.5%
  for both prefill and decode at 8K/32K/64K.
- Engine CPU is ~0.04-0.08 cores during prefill and ~0.94-0.98 cores during
  decode; the server process is ~0.01 cores. Main thread waits in `poll`,
  `VStepRunner` waits on `MTLSharedEvent`.
- `decode_gap_causes` (ssd_read, claim_wait, pool_release, replan) are all 0.
  PLE synchronous stage wait is 0.22-0.33 s per cold+hot pair (~1-1.5% of
  decode wall); streamed expert reads are overlapped.
- Decode cycle time is ~60-64 ms. At 8K/32K/64K DFlash2 delivers ~3.0-3.4
  tokens per verify cycle; 64K hot acceptance dropped to 0.378 and decode
  fell to 41.4 tok/s while cycle time stayed ~63 ms.

Conclusion from the profile: single-stream speed is limited by GPU kernel
work for the verify cycle, not CPU submission, PLE/SSD waiting, or the
scheduler.

## C++ tuning experiments

The C++ engine can be built with Command Line Tools against the prebuilt
1.8.2 `splash.metallib`; full `make` still requires Xcode's Metal compiler.

All numbers are one 512-token round on the M4 Air; thermal/DFlash variance is
large, so treat small differences as screening only.

| Configuration | 8K cold decode | 8K hot decode | Note |
|---|---:|---:|---|
| default (`--verify-rows auto`) | 51.6 | 61.4 | reference run |
| `--verify-rows all` | 51.1 | 57.4 | ~6.9 drafts/cycle, more work |
| fixed total verify rows = 4 | 40.9 | 43.8 | too few tokens/cycle |
| fixed total verify rows = 5 | 37.4 | 39.5 | slower |
| fixed total verify rows = 6 | 38.5 | 58.5 | noisy, not better |
| fixed total verify rows = 7 | 43.5 | 53.9 | not better |
| fixed total verify rows = 8 | 45.1 | 51.4 | not better |
| `SPLASH_LOCAL_DRAFT_SHARDS=2` | 57.1 | 58.3 | default computes 2 on M4 Air |
| `SPLASH_LOCAL_DRAFT_SHARDS=8` | 44.9 | 42.1 | slower |
| `SPLASH_LOCAL_DRAFT_SHARDS=16` | 38.4 | 40.9 | slower |
| `--max-concurrent-requests 1` | 41.0 | 50.2 | no gain |

Local-only measurement hooks added by this branch (unset by default, so
production behaviour is unchanged):

- `SPLASH_LOCAL_FIXED_VERIFY_ROWS=N` in `Runtime::chooseStep` forces a fixed
  total row count instead of `CostLine`/`VerifyBudget` selection.
- `SPLASH_LOCAL_DRAFT_SHARDS=N` in `ExecutionPlans::draftSelectorShards`
  overrides the calibrated power-of-two shard count.

No C++-only setting beat the shipped `auto` path. The next useful work is
inside the Metal verify/decode kernels, which requires an Xcode Metal
toolchain (not present on this machine; only Command Line Tools are
installed).

## tokenizers 1.0.0

Measured against the bundled `tokenizers 0.22.2` using the Qwen4
`tokenizer.json`: exact token-id parity on the 8K/32K/64K log corpus, median
encode time 3.81/15.19/31.24 ms -> 0.55/2.19/4.66 ms (~6.7-6.9x faster).
However Splash's `/status` showed 8 requests used 72.47 ms total
tokenization time (7 cache hits, 1 miss, 115,572 reused tokens), so the
end-to-end TTFT saving is ~0.015-0.017%. Splash 1.8.2 also runs
`transformers 5.15.1`, whose metadata pins `tokenizers>=0.22.0,<=0.23.0` and
which still relies on the 0.23 API; Splash server code uses old
`Tokenizer`/`DecodeStream` APIs. Do not replace the bundled package for this
tiny gain; revisit when Splash/transformers move to tokenizers v1.

## Lean-style invariants

The useful part of the Lean approach for future kernel work is to prove the
small finite facts before editing Metal: packed-weight index/layout equality,
verify-row ordering and lane-cap bounds, and speculative rollback/state
equivalence. These can be checked without changing floating-point order.
This branch does not include a kernel rewrite, so no proof is wired yet;
kernel changes need the Metal compiler first.
