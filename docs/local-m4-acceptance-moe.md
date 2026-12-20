# M4 Air acceptance retest, MoE analysis, tokenizers 1.0.0 and disposition

Date: 2026-12-17. Host: MacBook Air M4, 32 GB, 10-core GPU, fanless.
Plan A configuration and files were not modified during these tests; the service was stopped afterwards.

## DFlash2 acceptance retest (Plan A, 256K config, 512 output, temperature 0)

| Size | Kind | Acceptance (3 rounds) | Mean | tokens/cycle | Decode tok/s |
|---|---|---:|---:|---:|---:|
| 32K | cold | 0.352 / 0.395 / 0.458 | 0.402 | 2.8 / 3.1 / 3.1 | 37.1 / 42.1 / 40.4 |
| 32K | hot | 0.410 / 0.505 / 0.431 | 0.449 | 2.8 / 3.9 / 2.9 | 38.1 / 51.5 / 39.2 |
| 64K | cold | 0.433 / 0.685 / 0.437 | 0.518 | 2.8 / 4.5 / 2.7 | 36.4 / 53.0 / 33.6 |
| 64K | hot | 0.536 / 0.438 / 0.358 | 0.444 | 3.6 / 2.6 / 2.5 | 46.5 / 34.2 / 31.4 |

- Cold TTFT: 32K 92.14–106.42 s; 64K 220.81–233.36 s; hot TTFT 0.20–0.27 s.
- Pressure 11–13%; swap ~830–838 MB.
- Acceptance vs decode tok/s correlation across these 12 requests: ~0.807.
- Same-config range 0.352–0.685 and decode 31.4–53.0 tok/s is sample variation; the earlier one-off 64K hot 0.378 is within range, not a stable context cliff.
- Cold and hot streaming text for the same request were not identical at temperature 0, so the variance includes numeric/scheduling or draft-selection nondeterminism.
- No parameter change was adopted.

## MoE effective-bandwidth and grid check

Expert format: 6-bit affine group 64 (`af6g64`, 6.5 stored bits/weight).
Per expert: gate+up = 1,703,936 B; down = 851,968 B.

| Size | distinct experts/cycle | gate_up apparent BW | down apparent BW | load time / read per cycle |
|---|---:|---:|---:|---|
| 8K | 760.5 | 143.4 GB/s | 144.9 GB/s | 4.64 ms / 71.3 MiB |
| 32K | 950.8 | 150.9 GB/s | 152.2 GB/s | 11.02 ms / 182.3 MiB |
| 64K | 807.2 | 98.2 GB/s | 115.0 GB/s | 11.82 ms / 68.0 MiB |

Values above the nominal 120 GB/s show the routed-count/bytes estimate overcounts (cache reuse/overlap); treat as coarse. No obvious low-bandwidth headroom in MoE GEMMs.

Grid proxy (no hardware occupancy counters on this host):

- decode verify rows = 8, expert tile rows = 8;
- `gate_up`: 16 column threadgroups × ~19–24 active expert tiles; `down`: 32 × tiles;
- 64 threads/threadgroup → roughly 300–800 threadgroups per layer (~30–75 per GPU core). Grid is not obviously starved.
- `moe_expert_load` mixes asynchronous SSD read, staging/repack, slot copy and wait; census captures had different expert-cache states, so its 5–16 GB/s apparent values are not pure SSD throughput. It remains a candidate for overlap tracing, not a proven easy win.

## tokenizers 1.0.0

Splash 1.8.2 bundles `transformers 5.15.1` (requires `tokenizers>=0.22.0,<=0.23.0`) and `tokenizers 0.22.2`.
Isolated v1 test on Qwen4 tokenizer.json:

- encode median: 8K 3.81→0.55 ms, 32K 15.19→2.19 ms, 64K 31.24→4.66 ms (~6.7–6.9x); token IDs matched on the test corpus.
- 512-token decode stream: 0.34→0.09 ms; load+compile 168→298 ms.
- Splash `/status`: 8 requests totaled 72.47 ms tokenization (~9 ms avg); tokenizer cache 7 hits / 1 miss, 115,572 reused tokens.
- End-to-end TTFT effect ~0.015–0.017%; server CPU in decode ~0.01 core. v1 needs compile/DecodeStream API changes; not integrated.

## Disposition

- No speed patch from this investigation was kept; default auto verify rows and default draft shards remain best.
- C++ scan results (8K, single-round screening): default auto 51.6 cold / 61.4 hot; `--verify-rows all` 51.1/57.4; fixed rows 4–8 slower; draft shards 8/16 slower; `--max-concurrent-requests 1` no gain.
- Logits-head staged-tile trial reverted (no gain at 8K).
- Benchmark-repository records: see `flying1574/qwen4-35b-a3b-m4-32gb-bench` (`splash-optimization-investigation` in English and Simplified Chinese).
- If resumed: investigate DFlash2 nondeterminism/acceptance first; add real GPU timestamp/counter instrumentation before MoE kernel edits; optimize long-context prefill separately for TTFT.
