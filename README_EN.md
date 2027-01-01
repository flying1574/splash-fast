<div align="center">

<img src="assets/logo.svg" alt="Splash-fast Logo" width="128" height="128" />

<h1>Splash-fast</h1>

<p><strong>Local Qwen4-35B-A3B inference engine for a 32 GB MacBook Air M4</strong></p>

<p>
  Built for the 32 GB fanless MacBook Air M4, focused on the Metal path for Qwen4-35B-A3B.<br />
  Current default configuration: Unsloth UD-Q4_K_XL (GGUF) + RadixArk DFlash2 draft + NVFP4 KV + 24 GiB budget + 128K context.
</p>

<p>
  <a href="https://github.com/flying1574/splash-fast/releases"><strong>Release 1.1.5</strong></a>
  &nbsp;·&nbsp;
  <a href="#-benchmarks"><strong>Benchmarks</strong></a>
  &nbsp;·&nbsp;
  <a href="#-upstream-comparison"><strong>Upstream comparison</strong></a>
  &nbsp;·&nbsp;
  <a href="#-quick-start"><strong>Quick start</strong></a>
  &nbsp;·&nbsp;
  <a href="VERSIONS.md"><strong>Version map</strong></a>
  &nbsp;·&nbsp;
  <strong>English</strong> / <a href="README.md">简体中文</a>
</p>

<p>
  <a href="https://github.com/flying1574/splash-fast/releases"><img src="https://img.shields.io/github/v/release/flying1574/splash-fast?style=flat-square&color=2563eb&label=release" alt="Release" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Apache--2.0-16a34a?style=flat-square" alt="License" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%2026%20arm64-0f172a?style=flat-square&logo=apple" alt="Platform" />
  <img src="https://img.shields.io/badge/Metal-M4%2010--core-3b82f6?style=flat-square" alt="Metal" />
</p>

<p>
  <img src="https://img.shields.io/badge/8K%20Decode-55.2%20tok%2Fs-06b6d4?style=flat-square" alt="8K Decode" />
  <img src="https://img.shields.io/badge/8K%20Hot-57.4%20tok%2Fs-6366f1?style=flat-square" alt="8K Hot" />
  <img src="https://img.shields.io/badge/Context-128K-3b82f6?style=flat-square" alt="Context" />
  <img src="https://img.shields.io/badge/Budget-24%20GiB-0f172a?style=flat-square" alt="Budget" />
  <img src="https://img.shields.io/badge/API-OpenAI%20Compatible-111827?style=flat-square" alt="OpenAI Compatible" />
</p>

<br />

<img src="assets/cover_1920x1080.png" alt="Splash-fast cover" width="100%" />

</div>

---

## ✨ Why Splash-fast?

**Everything is measured on this M4 Air.** The engine keeps only changes confirmed by ABBA with the same model, KV and budget; the model may change, and a model change is measured again.

| Dimension | What it means |
| :--- | :--- |
| 🎯 **One clear target** | One machine: 32 GB fanless MacBook Air M4 (10-core GPU), 24 GiB engine budget, RadixArk DFlash2, NVFP4 KV, 128K context; the current default model is Unsloth UD-Q4_K_XL, previously QAT 5.2-bit MLX |
| 📏 **Same-machine A/B** | Every change set is tested in ABBA order (cold/hot), with kernel-level equivalence for long-context QSA and recorded acceptance, memory pressure and thermal state |
| 🧯 **Upgrade note** | `1.0.x` / `1.1.x` (mapped to upstream Splash 1.9.1 / 1.9.2) use persistent cache format v3 (RoPE fix): the old 23–25 GB v2 cache is not reused and the first long session needs a rebuild. Upstream 1.9.2 (`1.1.2`) empties every persistent cache once, so 1.1.1's cache is not reused either. `1.1.3` adds PM1 copy drafting on top of `1.1.2` without changing the cache format; `1.1.4` merges upstream Splash 1.9.3 (Glimmer/Pixtral support, Qwen GDN FP32 alignment, expert prefetch, encrypted SSD cache), so the persistent cache is rebuilt once; model weights, draft weights and KV format are unchanged; `1.1.5` adds upstream PR #1633 (Streamed MoE Chained Execution) on top of `1.1.4`, with no cache/weight/KV format change |
| 🔍 **Open results** | Raw TSVs, methods, negative experiments and the upstream 1.9.0 comparison are public in the [benchmark repository](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench) |
| 🧩 **Traceable versions** | Current independent release `1.1.5` (based on `1.1.4` / upstream Splash 1.9.3 + PR #1633, keeping PM1 copy drafting, M4 Air tuning and default-off ANE GDN prefill; `1.1.4` / `1.1.3` / `1.1.2` / `1.1.1` / `1.0.1` stay as fallbacks); each release maps to its upstream base, included changes and measured results in [VERSIONS.md](VERSIONS.md) |

---

<a id="performance"></a>
## 📊 Benchmarks

Platform: MacBook Air M4, 10-core GPU, 32 GB unified memory, fanless. All data: RadixArk DFlash2, NVFP4 KV, 24 GiB budget, 512 output tokens, `temperature=0`. **Two models**: section 0 is the current default Unsloth UD-Q4_K_XL; sections 1–3 and figures 1–4 are historical data measured with QAT 5.2-bit MLX before the model change. The two sets of numbers are not directly comparable.

### 0.0 Current default: Splash-fast 1.1.5 — 1.1.4 + PR #1633 Chained MoE (2027-01-01)

`1.1.5` adds upstream [PR #1633](https://github.com/incoai/splash/pull/1633) on top of `1.1.4` (full upstream Splash 1.9.3 merge, PM1 copy drafting, M4 Air tuning, default-off ANE GDN prefill, Glimmer/Pixtral support): Streamed MoE Chained Execution is now used for `MOE_TILES_ALL`, `MOE_TILES_RESIDENT`, and `MOE_TILES_LOADED`. The `1.1.4` notes on persistent-cache rebuild, Glimmer/Pixtral and GDN FP32 alignment still apply; `1.1.5` changes no cache, weight or KV format.

On-machine ABBA (1.1.4 vs 1.1.5; 8K/32K/64K, one cold/hot round each, 512 output tokens, `temperature=0`, 128K/24G/nvfp4/RadixArk DFlash2, ANE off, fresh server/cache per pass):

| Input | Cold decode 1.1.4 → 1.1.5 | Cold change | Hot decode 1.1.4 → 1.1.5 | Hot change |
|---:|---:|---:|---:|---:|
| 8K | 42.20 → 50.50 tok/s | **+19.7%** | 52.35 → 55.70 tok/s | +6.4% |
| 32K | 43.40 → 47.10 tok/s | **+8.5%** | 44.85 → 38.40 tok/s | −14.4% |
| 64K | 47.50 → 50.30 tok/s | **+5.9%** | 39.40 → 48.90 tok/s | +24.1% |

Cold TTFT: 8K 20.13 → 20.39 s, 32K 82.03 → 84.77 s, 64K 169.43 → 176.62 s (inside thermal drift; needs a rerun); `--verify-rows all` output was identical to 1.1.4. Details: [benchmark repository section 3.15](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md).

The `1.1.3` PM1 copy-drafting measurements below are kept as a baseline (`1.1.3` remains available via `SPLASH_PROFILE=m4air113`):

`1.1.3` adds Sparrow's **PM1 change-tracking copy drafting** on top of `1.1.2` (upstream Splash 1.9.2): `SPLASH_COPY_TRACK=0/1/2`, default `2`. It does not change model weights, KV format or persistent cache format; `1.1.2` remains available via `SPLASH_PROFILE=m4air112`. PM1 mainly helps **high-copy coding edits** (renames, local patches, verbatim rewrites); reasoning-heavy tasks see a smaller gain.

On-machine ABBA (`SPLASH_COPY_TRACK=0` vs `2`; pure rename coding task, 2980 characters, 6 runs with fresh server/cache, `temperature=0`, `max_tokens=1800`, 128K/24G/nvfp4/RadixArk DFlash2):

| Configuration | Decode tok/s (3 runs) | Mean | Mean acceptance | Final output |
|---|---:|---:|---:|---|
| `SPLASH_COPY_TRACK=0` | 91.50 / 91.48 / 91.12 | 91.37 | 77.3% | 6/6 identical (2980 chars) |
| `SPLASH_COPY_TRACK=2` | 104.95 / 113.68 / 104.78 | 107.80 | 85.7% | same |

- Mean decode **+18.0%**, median **+14.7%**; the slowest ON run (104.78) still beat the fastest OFF run (91.50) by **+14.5%**; all 6 runs had `finish=stop` and identical output hashes.
- Earlier 4-run ABBA on the same kind of task (3293 chars): mean **95.86 → 115.71 tok/s (+20.7%)**, acceptance **78.7% → 92.3%**, final output 4/4 identical.
- Generic 8K standard benchmark (one cold+hot round each): cold/hot decode 56.6 → 56.9 / 60.5 → 61.5 tok/s, no regression; prefill code is unchanged and the ~1 s cold-TTFT difference is single-round thermal noise.
- Under `--verify-rows all`, the same configuration repeats exactly; OFF/ON final code content matched, while hidden reasoning can phrase one near-tie differently. Under `--verify-rows auto`, hidden reasoning length varies but final output matched.
- Raw records: [benchmark repository section 3.12](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md).

### 0.1 1.1.2 baseline: Unsloth UD-Q4_K_M + Splash-fast 1.1.2 (2026-12-27, 3 rounds)

Model: the two `UD-Q4_K_M` shards of [`unsloth/Qwen4-35B-A3B-GGUF`](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) (~35 GB). 8K/32K/64K use the default 128K context; the 128K input (131,651 tokens, over the 131,071-token input limit of a 128K context) uses 256K context. `1.1.2-rc.1` (same engine code as `1.1.2`) ran three cold/hot rounds per size; TTFT, decode and acceptance are medians, prefill is the three-round mean:

| Input | Cold TTFT | Cold prefill | Cold decode | Cold acceptance | Hot TTFT | Hot decode |
|---:|---:|---:|---:|---:|---:|---:|
| 8K | 18.15 s | 459 tok/s | 55.2 tok/s | 0.574 | 0.11 s | 57.4 tok/s |
| 32K | 76.48 s | 431 tok/s | 48.7 tok/s | 0.473 | 0.23 s | 49.5 tok/s |
| 64K | 159.70 s | 409 tok/s | 49.8 tok/s | 0.577 | 0.20 s | 55.4 tok/s |
| 128K | 358.37 s | 375 tok/s | 44.7 tok/s | 0.533 | 0.28 s | 44.8 tok/s |

- Variation: cold decode 8K 49.1–66.2, 32K 47.8–56.2, 64K 49.8–53.2, 128K 43.2–48.0 tok/s, mostly following DFlash2 acceptance.
- Thermal state: 8K/32K stayed `nominal`, 64K crossed `nominal → fair`, and 128K was `fair` from the start; the historical 1.0.1 data was `fair` from 8K onward, so differences against 1.0.1 include thermal state.
- Matched-thermal ABBA against `1.1.1` (8K/32K, order `1.1.1 → 1.1.2-rc.1 → 1.1.2-rc.1 → 1.1.1`, fresh cache per pass): symmetric mean cold TTFT **20.93 vs 21.66 s** at 8K and **91.95 vs 90.45 s** at 32K; prefill 400 vs 385 / 359 vs 365 tok/s. Differences stay inside fanless thermal drift and acceptance variation: **upstream 1.9.2 gives no measurable single-request speed gain on this M4 with BF16 prefill**; its value here is the upstream fixes/features while keeping the ANE. See the [benchmark repository section 3.11](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md).
- Memory: resident routed experts **9,460 / 10,240** (92%) at 128K context and **9,407 / 10,240** (91%) at 256K context; PLE 10,986 MiB on SSD; request pressure ~14–18%, swap ~215 MiB, `system_pressure` normal.
- ANE quick check on `1.1.2-rc.1` (one 8K cold request per mode): off 17.68 s → P1 16.42 s (−7.1%) → P3 14.51 s (−17.9%); P3 `/status` `ane_gdn` is `state: on`, `pipelined: true`, all commands pipelined, 0 reruns; off by default.
- Tuning flags (same-session ABBA, no measurable gain, left at defaults): `--expert-file-cache on` (expert hit rate is already 99.7% with it off) and PR #1417's Hyper-Connection register tile (GPU time per cycle 70.47 → 70.92 ms). With streamed experts, the default `--verify-rows auto` does not repeat outputs run to run; compare two versions' outputs with `--verify-rows all`.
- Speed and 4/4 functional smoke checks only; no full Coding / Agent quality regression. Raw TSVs: [benchmark repository results/](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/tree/main/results). Historical 1.0.1 three-round data stays in the [Plan A document](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/plan-a-qat-splash.md).

### 0.2 Release `1.1.2`: upstream Splash 1.9.2 merged (2026-12-27)

- Merges upstream Splash 1.9.2 (`9b9c018a`) into the `1.1.1` engine (the 1.0.1 engine + default-off ANE GDN prefill): Qwen4 and Muse Glimmer prefill/decode kernel changes, wider INT8 prefill weight conditions, memory for long requests/vision tower lent to streamed experts, faster Q6_K/Q3_K/NVFP4 decode on M3/M4, conversation resume and API updates; the ANE split forces the 1.9.2 single-pass prefill command so the P3 pipeline covers the whole command.
- On this Mac, `--activations auto` still logs `bf16 throughout for this model on this GPU` (no INT8 prefill on M4).
- Costs/changes: upstream 1.9.2 **empties every persistent cache once**, so the `1.1.1` cache is not reused; temperature-0 outputs are not guaranteed bit-identical to 1.9.1; `/status` `schema_version` 9; the first start can spend up to two minutes compiling GPU kernels.
- Fallback: `1.1.1` (`SPLASH_PROFILE=m4air111`), `1.0.1` (`m4air101`), `1.0.0` (`m4air100`).

### 0.3 Release `1.1.1`: ANE GDN prefill (2026-12-24, measured with Unsloth UD-Q4_K_M)

`1.1.1` adds an optional Neural Engine prefill on top of the `1.0.1` engine: Qwen4's 30 GDN input projections (Q8_0) run on the ANE. It is off by default and turned on with environment variables:

| Setting | What it does | 8K cold TTFT | 32K cold TTFT |
|---|---|---:|---:|
| Unset (default) | Same as `1.0.1`; outputs bit-identical under `--verify-rows all` | 19.95 s | 94.48 s |
| `SPLASH_ANE_GDN=1` | P1: GDN projections on the ANE, the GPU waits for them | 18.02 s (−9.7%) | 82.18 s (−13.0%) |
| `SPLASH_ANE_GDN=1 SPLASH_ANE_GDN_PIPELINE=1` | P3: a layer's chunks interleave so ANE time hides behind GPU work | 17.51 s (**−12.2%**) | 75.52 s (**−20.1%**) |

- From a clean, symmetric three-way comparison on one binary. Decode is unchanged; the ANE does not run in decode.
- Cost: the ANE program holds about 245 MiB, so resident KV drops from 159,744 to 114,688 tokens. Outputs are not bit-identical to ANE off (fp16 on the ANE, about 3.4e-4 relative error).
- Stability: 30-minute agent runs with the external disk at 40 Gb/s: P3 232/232; with saturated disk reads and 72% of ANE commands pipelined, P3 86/87 and ANE off 75/75, no ANE reruns.
- If the target does not qualify (not a Qwen4 GGUF, GDN projections not Q8_0) or the ANE program cannot start, the engine logs the reason and stays on the GPU; `/status` shows `ane_gdn.state: on` only when it is active. The ANE path uses a private interface that a macOS update could disable.
- Details: [release notes](docs/release-notes/1.1.1.md) and the benchmark repository's [ANE design and measurements](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/ane-prefill-design.md).

### 1. Release `1.0.1` (mapped to upstream Splash 1.9.1, 2026-12-22; measured with QAT 5.2-bit)

- Built on official Splash 1.9.1 (`4250b866`) with only the default-off M4 measurement hooks; PR #1308 is not included (rc1 showed no prefill gain and variable decode/acceptance).
- Versus `1.0.0`: Plan A cold TTFT medians at 8K/32K/64K/128K improved about **−12.9% / −10.2% / −8.9% / −7.2%** (1.9.1 candidate vs 1.0.0 ABBA; attributed mainly to upstream 1.9.1 prefill/prefix changes).
- Versus official 1.9.1: 128K three-round matched-thermal ABBA cold TTFT median **400.38 s vs 410.69 s**, cold prefill **329 vs 321 tok/s**, cold decode **35.3 vs 36.3 tok/s**, cold acceptance **0.369 vs 0.363** — inside fanless thermal drift, no independent gain.
- Cost: persistent cache format v3 requires one rebuild of the old v2 cache; resident routed experts **9,300 vs 9,368 / 10,240**; outputs are not bit-identical to 1.8.2.
- Figures 1–2 below show the `1.0.0` baseline/optimization ladder; `1.0.1` numbers are above and in the [release notes](docs/release-notes/1.0.1.md). Pre-release tags `1.9.1-m4air.1-rc1/rc2` were build snapshots; the public release number is `1.0.1`.

### 2. M4 Air baseline and optimization ladder (historical, QAT 5.2-bit)

<p align="center">
  <img src="assets/benchmarks/01_m4air_baseline.png" alt="M4 Air baseline: stock Splash 1.8.2 cold TTFT and decode" width="100%" />
</p>

<p align="center">
  <img src="assets/benchmarks/02_optimization_ladder.png" alt="Splash-fast 1.0.0 optimization ladder and same-machine A/B results" width="100%" />
</p>

- A cold 128K prefill takes about 7 minutes and 256K about 16 minutes; keep 128K for daily work and treat 256K / 272K as manual experiments.
- This fanless machine drifts 20–40% between sessions; only compare versions inside one ABBA run. Thermal state, memory pressure, acceptance and raw TSVs are in the [benchmark repository](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md).

### 3. Three-way comparison with upstream 1.9.0 (historical, QAT 5.2-bit)

<p align="center">
  <img src="assets/benchmarks/03_threeway_vs_upstream.png" alt="Splash-fast 1.0.0 vs upstream Splash 1.9.0 three-way comparison" width="100%" />
</p>

---

## 🔍 Upstream comparison

> **Version note: upstream never released 1.8.3.** The official Splash tags jump from **1.8.2** (2026-12-14, `dc47951c`) to **1.9.0** (2026-12-20, `5ec5eb71`), then **1.9.1** (`4250b866`) and **1.9.2** (`9b9c018a`). Current independent release **`1.1.3` is based on `1.1.2` (mapped to upstream Splash 1.9.2) and includes PM1 copy drafting from Sparrow** (the `1.1.1` 1.9.1 engine plus default-off ANE GDN prefill + upstream 1.9.2). Matched-thermal ABBA shows no stable difference between `1.1.2-rc.1` and `1.1.1` at 8K/32K (mean cold TTFT 20.93 vs 21.66 / 91.95 vs 90.45 s); there is no measurable 1.9.2 single-request speed gain on this Mac, and the single-arm three-round figures 18.15 / 76.48 / 159.70 / 358.37 s are mostly thermal-state effects (see above). `1.0.1` is equivalent to official 1.9.1 in a 128K three-round matched-thermal Plan A test, and the prefill gain seen versus `1.0.0` comes from upstream 1.9.1. The table below is the historical `1.0.0` versus 1.9.0 comparison.

| Dimension | Upstream Splash 1.8.2 | Upstream Splash 1.9.0 | Splash-fast 1.0.0 |
| :--- | :--- | :--- | :--- |
| **Base commit** | `dc47951c` (2026-12-14) | `5ec5eb71` (2026-12-20, 41 commits after 1.8.2) | 1.8.2 + selected upstream PRs/fixes |
| **M4 Air result** | Baseline; cold TTFT and decode cycle unoptimized (step-by-step A/B of 1.0.0 is shown above) | Three-way ABBA at matched thermal state: 90.0 ms verify cycle, **no single-request difference** vs 1.0.0's 90.2 ms | 90.2 ms at matched thermal state; measured step-by-step gains are shown above |
| **Persistent cache** | Format v2 | Format **v3** (RoPE fix; switching requires rebuilding the 23 GB cache) | Format **v2** (no rebuild) |
| **Resident routed experts** | — | Default concurrent planning: 9,421 → **9,234** / 10,240 (9,298 with `--max-concurrent-requests 1`) | 9,421 / 10,240 (measured for 1.0.0) |
| **Pros** | Stable, upstream baseline, compatible with existing cache | Newer upstream kernels (row-aware projections, GDN/attention tiling, M3/M4 8-row alignment), sparse decode workspace allocation, RoPE frequency fix, compressed prompt index, concurrency limit 64; more features and correctness fixes | Only changes verified as effective or safe on M4 Air: QSA sparse prefill, decode cycle, expert SSD reads, QSA indexer; same cache format; default-off M4 measurement hooks; continuing on-machine regression |
| **Cons** | Cold prefill and decode cycle unoptimized | **No measurable single-request gain** on this M4 Air; cache format upgrade adds a 23 GB rebuild; fewer resident experts; changed summation order means outputs are not bit-identical to 1.8.2 | Still on 1.8.2: lacks upstream 1.9.0's RoPE fix, sparse decode workspace, compressed prompt index and other new features; only verified on this M4 Air, text-only single-request path |
| **Recommendation** | Baseline / fallback | Large-memory or multi-concurrent setups, or when the latest upstream fixes are needed; re-test on this machine after a 1.9.x release | **Default for this 32 GB M4 Air**: 128K daily context, measured stability and gains |

**Verdict:** 1.9.0 is not without progress — its improvements simply did not translate into wall-clock gains for single-request work on this fanless M4 Air, while carrying the cost of rebuilding the 23 GB cache and fewer resident experts. 1.0.0 stays on the stable 1.8.2 base with the four verified change sets; we will re-evaluate future upstream 1.9.x releases.

---

## 🧱 Architecture

<p align="center">
  <img src="assets/benchmarks/04_architecture.png" alt="Splash-fast 1.0.0 architecture and version origin" width="100%" />
</p>

The engine reads both MLX safetensors and GGUF weights: the current default is Unsloth UD-Q4_K_XL GGUF (~36.6 GB), previously QAT 5.2-bit MLX (34.5 GiB); the RadixArk DFlash2 draft (753 MiB), NVFP4 KV, 128K context and 24 GiB budget are unchanged. Splash-fast changes only the engine path: QSA sparse attention, DFlash2 speculative decoding with target verification, M4 Metal kernels, SSD prefix cache and an OpenAI-compatible API. The 1.0.0 origin structure shown above still applies to 1.1.3's engine layer; 1.1.3 also adds PM1 copy drafting from Sparrow.

---

## 🚀 Quick start

### 1. Download, verify and extract

```bash
VERSION=1.1.5
curl -fLO "https://github.com/flying1574/splash-fast/releases/download/${VERSION}/splash-${VERSION}-arm64-macos26.tar.gz"
curl -fLO "https://github.com/flying1574/splash-fast/releases/download/${VERSION}/splash-${VERSION}-arm64-macos26.tar.gz.sha256"
test "$(tr -d '[:space:]' < "splash-${VERSION}-arm64-macos26.tar.gz.sha256")" = "$(shasum -a 256 "splash-${VERSION}-arm64-macos26.tar.gz" | awk '{print $1}')"
tar -xzf "splash-${VERSION}-arm64-macos26.tar.gz"
cd "splash-${VERSION}-arm64-macos26"
```

The archive is a self-contained arm64 macOS 26 runtime (launcher, bundled Python, engine and Metal library). It is not a Homebrew bottle and contains no model weights.

### 2. Prepare the model and draft

```bash
python3 -m pip install -U "huggingface_hub[cli]"
mkdir -p models
hf download unsloth/Qwen4-35B-A3B-GGUF --include "UD-Q4_K_XL/*" --local-dir models/unsloth-qwen4-35b-a3b-gguf
hf download RadixArk/Qwen4-35B-A3B-Dflash2 --local-dir models/dflash2-radixark
```

The main model is the two GGUF shards under `UD-Q4_K_XL/` (25.1 GB + 11.5 GB); the draft is ≈ 753 MiB. A ModelScope mirror is often faster from mainland China; verify hashes after downloading.

### 3. Serve

```bash
./python/bin/python3 -s -u install/launcher.py serve \
  --model local/qwen4-unsloth-ud-q4-k-xl \
  --model-dir "$PWD/models/unsloth-qwen4-35b-a3b-gguf/UD-Q4_K_XL" \
  --draft-model "$PWD/models/dflash2-radixark" \
  --language-only --offline \
  --host 127.0.0.1 --port 18800 \
  --max-memory 24G --max-context 128K \
  --kv-format nvfp4 --cached-states exact \
  --persistent-cache --cache-dir "$PWD/cache/splash" --max-cache-disk 24G \
  --served-model-name qwen4 --announce-served-name
```

The OpenAI-compatible API is then at `http://127.0.0.1:18800/v1` (model `qwen4`). For LAN access use `--host 0.0.0.0` and configure authentication (see [server configuration](docs/server.md)); Splash listens on loopback without authentication by default. `1.1.3` enables PM1 by default (`SPLASH_COPY_TRACK=2`); set `SPLASH_COPY_TRACK=0` for A/B comparisons. To speed up prefill with the Neural Engine, prefix the command with `SPLASH_ANE_GDN=1 SPLASH_ANE_GDN_PIPELINE=1` (see section 0.3 above). Add `--lora DIR` to load a PEFT adapter. An input of ~131K tokens needs `--max-context 256K` (a 128K context's input limit is 131,071 tokens); 256K / 272K are manual experiments, keep 128K for daily work. `--persistent-cache` keeps the SSD prefix cache across restarts; the first cold request after a cache change pays a full prefill. Other tuning flags showed no gain and need not be passed; see section 0 above.

---

## 🗺️ Releases and versioning

Splash-fast uses independent semantic version numbers (`MAJOR.MINOR.PATCH`), not upstream Splash's version numbers.

- Current release: **`1.1.5`** (independent version, based on `1.1.4` / upstream Splash 1.9.3 + PR #1633, keeping PM1 copy drafting, M4 Air tuning and default-off ANE GDN prefill; `1.1.4` / `1.1.3` / `1.1.2` / `1.1.1` / `1.0.1` stay as fallbacks)
  - Archive: `splash-1.1.5-arm64-macos26.tar.gz` (no model weights)
  - Release: [Releases](https://github.com/flying1574/splash-fast/releases) · [1.1.5](https://github.com/flying1574/splash-fast/releases/tag/1.1.5)
  - Archives are built and published by the `Splash-fast release` workflow (`.github/workflows/m4-air-release.yml`) from the tagged commit.
- Full map: [VERSIONS.md](VERSIONS.md) · [简体中文](VERSIONS.zh-CN.md) — our version ↔ upstream Splash base ↔ included PRs/fixes ↔ measured optimizations, plus the legacy `1.8.2-m4air.1`–`.4` lineage.
- Fallback: `1.1.2` (`m4air112`), `1.1.1` (`m4air111`), `1.0.1` (`m4air101`) and `1.0.0` (`m4air100`) are standalone archives; there is no automatic downgrade.

---

## ⚠️ Limitations

- **One machine**: every number was measured on a single fanless M4 Air 32 GB, text-only (`--language-only`). No claims for other Macs, other models or vision.
- **Quality not fully regressed**: the current Unsloth UD-Q4_K_XL and the 1.1.5 Glimmer/Pixtral paths do not yet have a full quality regression; this does not show they are equivalent to QAT 5.2-bit or the official models.
- **Fanless variance**: 20–40% between sessions; small deltas need ABBA within one session. Figures labeled estimated in the benchmark repository are estimates, not end-to-end measurements.
- **Weights are separate**: model and draft weights (and their licenses) are not redistributed here.
- **Independent project**: not affiliated with or endorsed by Inco AI, and not an upstream Splash release. Please report regressions here; upstream Splash issues belong in [incoai/splash](https://github.com/incoai/splash/issues).

---

## 📚 Documentation and benchmarks

- Version map: [VERSIONS.md](VERSIONS.md) · [简体中文](VERSIONS.zh-CN.md)
- M4 Air tuning notes: [local-m4-air.md](docs/local-m4-air.md), [decode profile](docs/local-m4-decode-profile.md), [decode census](docs/local-m4-decode-census.md), [MoE acceptance](docs/local-m4-acceptance-moe.md)
- Release notes: [1.1.5](docs/release-notes/1.1.5.md), [1.1.4](docs/release-notes/1.1.4.md), [1.1.3](docs/release-notes/1.1.3.md), [1.1.2](docs/release-notes/1.1.2.md), [1.1.1](docs/release-notes/1.1.1.md), [1.0.1](docs/release-notes/1.0.1.md), [1.0.0](docs/release-notes/1.0.0.md), and historical snapshots ([1.8.2-m4air.4](docs/release-notes/1.8.2-m4air.4.md), [1.8.2-m4air.3](docs/release-notes/1.8.2-m4air.3.md), [1.8.2-m4air.2](docs/release-notes/1.8.2-m4air.2.md), [1.8.2-m4air.1](docs/release-notes/1.8.2-m4air.1.md))
- Full benchmark story and deployment guide: [qwen4-35b-a3b-m4-32gb-bench](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench) ([splash-fast notes](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md) · [Plan A](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/plan-a-qat-splash.md); the file keeps its old name, its content now covers the Unsloth configuration)
- Engine documentation: [docs/README.md](docs/README.md)

---

## 🙏 References and credits

- **[YanTianlong-01/sparrow](https://github.com/YanTianlong-01/sparrow)** (Apache-2.0) is a Splash 1.9.2 optimization fork for 16 GB Apple Silicon. `1.1.3` references and ports its **PM1 Change-Tracking Copy-Drafting**:
  - Technical points: adds a CopyTrack cursor to `LookupIndex` that bridges local edits across a 64-token window and learns repeated substitution rules (`old → new`); controlled by `SPLASH_COPY_TRACK=0/1/2`, default `2`.
  - Changes: `runtime/model/LookupProposals.hpp`, `runtime/model/LookupProposals.cpp`, `runtime/model/Runtime.cpp` (`lookup.append(tokens, true)` on decode commit).
  - Reference implementation: Sparrow commit `cd3529e4c76e7dc6d6cdb191a5f2eafc1716efd0`; Sparrow's PM1 was inspired by [0xbyt4/permalloy](https://github.com/0xbyt4/permalloy) (MIT) `src/copy.zig`.
- This repository adopts **only PM1**. Sparrow's other changes are not included: H1 Thin-KV NVMe spilling, B3 Prefill↔Decode memory borrowing, Cache-Aware MoE Routing (`SPLASH_CACHE_DELTA`), H2 Persistent Cold Sessions and PM3 Top-K. H2's equivalent is upstream's existing `--persistent-cache`, already enabled by the daily launcher here.
- See Sparrow's `NOTICE` for its full modification list and [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES) for license attribution.

## 📄 Origin and license

- The engine source comes from upstream [Splash](https://github.com/incoai/splash) 1.9.3 (Apache-2.0), including the upstream PRs/fixes listed in [VERSIONS.md](VERSIONS.md) and default-off M4 measurement hooks; the PM1 copy drafting in `1.1.3` is referenced and ported from [Sparrow](https://github.com/YanTianlong-01/sparrow) (Apache-2.0), which was inspired by [permalloy](https://github.com/0xbyt4/permalloy) (MIT) — see "References and credits". The original engine documentation is under `docs/`. This is an independently maintained repository and is not endorsed by upstream.

See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES). Model and draft weights keep their own licenses.
