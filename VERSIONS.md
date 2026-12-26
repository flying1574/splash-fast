# Version map

Splash-fast uses its **own** release version numbers (`MAJOR.MINOR.PATCH`, no `v` prefix), independent of upstream Splash. This page maps every Splash-fast release to the upstream Splash base it is built on, the upstream pull requests and fixes it includes, and the effect measured on the fanless MacBook Air M4 32 GB test machine.

**简体中文**: [VERSIONS.zh-CN.md](VERSIONS.zh-CN.md)

Rules:

- Engine behavior is only changed by upstream Splash commits/PRs or small project-specific fixes that are listed in the table.
- A release never implies upstream endorsement; upstream Splash (`incoai/splash`) remains the canonical project.
- Releases use independent version numbers (`MAJOR.MINOR.PATCH`), mapped to the upstream base in this table; `-rc.N` is only a pre-release build snapshot. `1.9.1-m4air.1-rc1/rc2` were upstream-1.9.1 candidate build tags (released as **`1.0.1`**); `1.1.0-rc.1` was the candidate of **`1.1.1`**: the tag `1.1.0` in this repository is upstream Splash's own 1.1.0 (2026-09), so the release number skips it; `1.1.2-rc.1` was the candidate of **`1.1.2`**.
- Rows before `1.1.1` were measured with Qwen4-35B-A3B QAT 5.2-bit MLX; `1.1.1` onward use Unsloth UD-Q4_K_M GGUF (the current Plan A model).
- All M4 Air numbers are from one fanless MacBook Air M4 32 GB with RadixArk DFlash2 + `nvfp4` KV + 128K context + 24 GiB budget; raw data and full methods are in the [benchmark repository](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench).

## Releases of this repository

| Splash-fast | Date | Upstream Splash base | Upstream changes included | Optimizations measured on the M4 Air |
|---|---|---|---|---|
| `1.1.2` | 2026-12-27 | Splash **1.9.2** (`9b9c018a`) | Upstream 1.9.2 merged into the `1.1.1` engine (default-off ANE GDN prefill kept; ANE split adjusted for 1.9.2 single-pass prefill commands) | **Matched-thermal ABBA shows no stable difference from `1.1.1`** (8K/32K symmetric mean cold TTFT 20.93 vs 21.66 / 91.95 vs 90.45 s, inside thermal drift/acceptance variation): upstream 1.9.2 gives **no measurable single-request speed gain** on this M4 with BF16 prefill. Single-arm three rounds (8K/32K at `nominal`): 8K/32K/64K/128K cold TTFT 18.15 / 76.48 / 159.70 / 358.37 s, cold decode 55.2 / 48.7 / 49.8 / 44.7 tok/s, cold acceptance 0.574 / 0.473 / 0.577 / 0.533. ANE P3 8K cold TTFT 17.68 → 14.51 s (all commands pipelined, 0 reruns). Upstream 1.9.2 empties every persistent cache once; `--activations auto` still resolves to BF16 prefill here. Raw data: [benchmark repository section 3.11](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md) |
| `1.1.1` | 2026-12-24 | Splash **1.9.1** (`4250b866`) | Same engine as `1.0.1`, plus Splash-fast's ANE GDN prefill (off by default; `SPLASH_ANE_GDN=1`, `SPLASH_ANE_GDN_PIPELINE=1`) | ANE off: outputs bit-identical to `1.0.1` under `--verify-rows all`, same memory plan, speed inside thermal drift. ANE on (Unsloth UD-Q4_K_M): 8K/32K cold TTFT P3 **−12.2% / −20.1%**, decode unchanged; resident KV 159,744 → 114,688 tokens |
| `1.0.1` | 2026-12-22 | Splash **1.9.1** (`4250b866`) | Upstream 1.9.1 unchanged; only default-off M4 measurement hooks (PR #1308 removed) | Plan A vs `1.0.0`: 8K/32K/64K/128K cold TTFT about **−12.9% / −10.2% / −8.9% / −7.2%**. Vs official 1.9.1, 128K three-round matched-thermal: cold TTFT 400.38 vs 410.69 s, cold decode 35.3 vs 36.3 tok/s, acceptance 0.369 vs 0.363 — no independent gain. Cache format v3, old v2 cache needs a rebuild |
| `1.0.0` | 2026-12-21 | Splash **1.8.2** (`dc47951c`) | [PR #1233](https://github.com/incoai/splash/pull/1233); [PR #1307](https://github.com/incoai/splash/pull/1307), [#1245](https://github.com/incoai/splash/pull/1245), [#1246](https://github.com/incoai/splash/pull/1246), [#1200](https://github.com/incoai/splash/pull/1200), [#1257](https://github.com/incoai/splash/pull/1257), [#1224](https://github.com/incoai/splash/pull/1224), [#1269](https://github.com/incoai/splash/pull/1269), [#1215](https://github.com/incoai/splash/pull/1215) subset; `ExpertStore` 64-place staging cap (`ceb56d0e`), [PR #1308](https://github.com/incoai/splash/pull/1308), inline `BufferList` (`c9ada268`); [PR #1333](https://github.com/incoai/splash/pull/1333) QSA slice | Cumulative on top of official Splash 1.8.2: cold TTFT −5.2% (32K) / −5.9% (64K) from #1233, a further −5.6% (8K) / −4.6% (32K) / −2.2% (64K) and decode verify cycle −4.18% from the PR set, verify cycle −3.01% overall (−7.26% matched thermal) and expert SSD miss reads −33.9% from the decode set; QSA block-indexer kernel −21% to −24% and estimated cold TTFT −0.4% to −1.1% from #1333. First independent release; same engine code as the legacy `1.8.2-m4air.4` fork snapshot. |

No release has been cut for the upstream 1.9.0 experiment; see the legacy lineage below.

## Legacy lineage (before the independent versioning)

These are the pre-1.0 snapshot tags from the legacy repository. They share the same engine baseline and are recorded here so the history and measurements are not lost. Upstream base for all of them is Splash 1.8.2 (`dc47951c`) unless noted.

| Legacy tag | Upstream changes added | Incremental optimization measured on the M4 Air |
|---|---|---|
| `1.8.2-m4air.1` | [PR #1233](https://github.com/incoai/splash/pull/1233): per-part block lists for Qwen4 QSA sparse prefill | Cold TTFT vs official 1.8.2: 32K **−5.2%**, 64K **−5.9%** |
| `1.8.2-m4air.2` | [#1307](https://github.com/incoai/splash/pull/1307), [#1245](https://github.com/incoai/splash/pull/1245), [#1246](https://github.com/incoai/splash/pull/1246), [#1200](https://github.com/incoai/splash/pull/1200), [#1257](https://github.com/incoai/splash/pull/1257), [#1224](https://github.com/incoai/splash/pull/1224), [#1269](https://github.com/incoai/splash/pull/1269), [#1215](https://github.com/incoai/splash/pull/1215) subset | Cold TTFT: 8K **−5.6%**, 32K **−4.6%**, 64K **−2.2%**; decode verify cycle mean **−4.18%** |
| `1.8.2-m4air.3` | `ExpertStore` 64-place staging cap (`ceb56d0e`), [PR #1308](https://github.com/incoai/splash/pull/1308), inline `BufferList` (`c9ada268`) | Verify cycle **−3.01%** (12-pair mean), **−7.26%** at matched thermal state; expert SSD miss reads **−33.9%**; end-to-end decode **+3.23%** |
| `1.8.2-m4air.4` → **`1.0.0`** | [PR #1333](https://github.com/incoai/splash/pull/1333) QSA slice: 64-row block-indexer scoring, 12-bit two-pass top-k, PLE scratch reuse | QSA block-indexer kernel **−21% to −24%**; attention total **−3.9% to −13.1%**; output digest identical; estimated cold TTFT **−0.4% to −1.1%** |
| `1.9.0-m4air.1-rc1` (not adopted) | Upstream Splash **1.9.0** + [PR #1308](https://github.com/incoai/splash/pull/1308) + M4 measurement hooks | Matched-thermal verify cycle 90.2 / 90.0 / 90.5 ms (Splash-fast 1.8.2 / upstream 1.9.0 / Splash-fast 1.9.0); no measurable gain, and upstream 1.9.0 changes the persistent cache format and lowers resident experts (9,421 → 9,234). Not part of `1.0.0`. |
| `1.9.1-m4air.1-rc1` (not adopted) | Upstream Splash **1.9.1** + [PR #1308](https://github.com/incoai/splash/pull/1308) + M4 measurement hooks | Plan A 8K/32K/64K/128K against official 1.9.1 showed no measurable prefill gain and lower cold decode/acceptance (128K acceptance 0.357 vs 0.456); PR #1308 was removed for rc2 |
| `1.9.1-m4air.1-rc2` → **`1.0.1`** | Upstream Splash **1.9.1** + M4 measurement hooks | 128K three-round matched-thermal equivalent to official 1.9.1 (cold TTFT 400.38 vs 410.69 s, cold acceptance 0.369 vs 0.363); promoted after removing #1308, finalized as independent version `1.0.1` |

## Per-change details

- **PR #1233** — per-part block lists for the Qwen4 QSA sparse prefill; output change is limited to BF16 rounding order.
- **Kernel / decode PR set** — #1307 (sparse-attention block base pointers, NVFP4 unfold, GQA step), #1245 (single-split attention reduce fast path), #1246 (GDN prefill scan, two state rows per lane), #1200 (greedy argmax `float4` vectorization), #1257 (prefill PLE `pread` off the main loop), #1224 (reuse target temporary memory for draft context during prefill), #1269 (SSD reader 8-block task batching), #1215 subset (packed token index `uint32`, parallel index rebuild, fewer scans).
- **Decode set** — `ExpertStore` staging cap 256 → 64 slots with `retireAhead()` (releases ~495 MiB for resident routed experts, 9,153 → 9,417 / 10,240); PR #1308 instantiates fused `_f32` GGUF decode kernels for small-M projections such as the DFlash2 draft LM head; `c9ada268` binds the `BufferList` inline to remove per-layer dispatch allocations.
- **PR #1333 QSA slice** — `BLOCK_INDEXER_PREFILL_ROWS = 64` (each staged block index serves 64 queries), `scoreGroups` multi-step scoring for prefill and verify-tree, 12-bit two-pass radix top-k (two score reads per row, `uint32` block IDs up to 65,536 blocks / 256K), streamed PLE scratch reuse (`carried = false`), and a M4 10-core staged K-split guard. The fine-row (17–192 rows) and 64-lane concurrency parts of #1333 were not included because single-request DFlash2 verifies fewer rows and does not use those paths.

## Upstream sync policy

- Each row records the upstream Splash version and commit. When a new upstream release appears, it is compared on this M4 Air first (same A/B rules as the benchmark repository) before a new Splash-fast release adopts it.
- Upstream `1.9.0` was tested and **not adopted** for `1.0.0`: no measurable single-request gain, persistent cache format change (rebuild required) and lower resident experts.
- Changes in this repository without an upstream PR link are project-specific fixes and must be listed here before a release.
