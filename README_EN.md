<div align="center">

<img src="assets/logo.svg" alt="Splash-fast Logo" width="128" height="128" />

<h1>Splash-fast</h1>

<p><strong>Local Qwen4-35B-A3B inference engine for a 32 GB MacBook Air M4</strong></p>

<p>
  Built for the 32 GB fanless MacBook Air M4, focused on the Metal path for Qwen4-35B-A3B.<br />
  Measured configuration: QAT 5.2-bit model + RadixArk DFlash2 draft + NVFP4 KV + 24 GiB budget + 128K context.
</p>

<p>
  <a href="https://github.com/flying1574/splash-fast/releases"><strong>Release 1.0.1</strong></a>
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
  <img src="https://img.shields.io/badge/8K%20Decode-49.6%20tok%2Fs-06b6d4?style=flat-square" alt="8K Decode" />
  <img src="https://img.shields.io/badge/8K%20Hot-51.3%20tok%2Fs-6366f1?style=flat-square" alt="8K Hot" />
  <img src="https://img.shields.io/badge/Context-128K-3b82f6?style=flat-square" alt="Context" />
  <img src="https://img.shields.io/badge/Budget-24%20GiB-0f172a?style=flat-square" alt="Budget" />
  <img src="https://img.shields.io/badge/API-OpenAI%20Compatible-111827?style=flat-square" alt="OpenAI Compatible" />
</p>

<br />

<img src="assets/cover_1920x1080.png" alt="Splash-fast cover" width="100%" />

</div>

---

## ✨ Why Splash-fast?

**Everything is measured on this M4 Air.** Same model, same quantization, same KV: only engine changes that we can verify are kept.

| Dimension | What it means |
| :--- | :--- |
| 🎯 **One clear target** | 32 GB fanless MacBook Air M4 (10-core GPU), 24 GiB engine budget, QAT 5.2-bit, RadixArk DFlash2, NVFP4 KV, 128K context |
| 📏 **Same-machine A/B** | Every change set is tested in ABBA order (cold/hot), with kernel-level equivalence for long-context QSA and recorded acceptance, memory pressure and thermal state |
| 🧯 **Upgrade note** | `1.0.1` (mapped to upstream Splash 1.9.1) uses persistent cache format v3 (RoPE fix): the old 23–25 GB v2 cache is not reused and the first long session needs a rebuild. Model weights, draft weights and KV format are unchanged |
| 🔍 **Open results** | Raw TSVs, methods, negative experiments and the upstream 1.9.0 comparison are public in the [benchmark repository](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench) |
| 🧩 **Traceable versions** | Current independent release `1.0.1` (mapped to upstream Splash 1.9.1; `1.0.0` stays as fallback); each release maps to its upstream base, included changes and measured results in [VERSIONS.md](VERSIONS.md) |

---

<a id="performance"></a>
## 📊 Benchmarks

Platform: MacBook Air M4, 10-core GPU, 32 GB unified memory, fanless. Configuration: Qwen4-35B-A3B QAT 5.2-bit MLX, RadixArk DFlash2, NVFP4 KV, 128K context, 24 GiB budget, 512 output tokens, `temperature=0`.

### 0. Current release: `1.0.1` (mapped to upstream Splash 1.9.1, 2026-12-22)

- Built on official Splash 1.9.1 (`4250b866`) with only the default-off M4 measurement hooks; PR #1308 is not included (rc1 showed no prefill gain and variable decode/acceptance).
- Versus `1.0.0`: Plan A cold TTFT medians at 8K/32K/64K/128K improved about **−12.9% / −10.2% / −8.9% / −7.2%** (1.9.1 candidate vs 1.0.0 ABBA; attributed mainly to upstream 1.9.1 prefill/prefix changes).
- Versus official 1.9.1: 128K three-round matched-thermal ABBA cold TTFT median **400.38 s vs 410.69 s**, cold prefill **329 vs 321 tok/s**, cold decode **35.3 vs 36.3 tok/s**, cold acceptance **0.369 vs 0.363** — inside fanless thermal drift, no independent gain.
- Cost: persistent cache format v3 requires one rebuild of the old v2 cache; resident routed experts **9,300 vs 9,368 / 10,240**; outputs are not bit-identical to 1.8.2.
- Figures 1–2 below show the `1.0.0` baseline/optimization ladder; `1.0.1` numbers are above and in the [release notes](docs/release-notes/1.0.1.md). Pre-release tags `1.9.1-m4air.1-rc1/rc2` were build snapshots; the public release number is `1.0.1`.

### 1. M4 Air baseline and optimization ladder

<p align="center">
  <img src="assets/benchmarks/01_m4air_baseline.png" alt="M4 Air baseline: stock Splash 1.8.2 cold TTFT and decode" width="100%" />
</p>

<p align="center">
  <img src="assets/benchmarks/02_optimization_ladder.png" alt="Splash-fast 1.0.0 optimization ladder and same-machine A/B results" width="100%" />
</p>

- A cold 128K prefill takes about 7 minutes and 256K about 16 minutes; keep 128K for daily work and treat 256K / 272K as manual experiments.
- This fanless machine drifts 20–40% between sessions; only compare versions inside one ABBA run. Thermal state, memory pressure, acceptance and raw TSVs are in the [benchmark repository](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md).

### 2. Three-way comparison with the latest upstream

<p align="center">
  <img src="assets/benchmarks/03_threeway_vs_upstream.png" alt="Splash-fast 1.0.0 vs upstream Splash 1.9.0 three-way comparison" width="100%" />
</p>

---

## 🔍 Upstream comparison

> **Version note: upstream never released 1.8.3.** The official Splash tags jump from **1.8.2** (2026-12-14, `dc47951c`) to **1.9.0** (2026-12-20, `5ec5eb71`), then **1.9.1** (`4250b866`). Current independent release **`1.0.1` maps to upstream Splash 1.9.1**; against official 1.9.1 in a 128K three-round matched-thermal Plan A test it is equivalent, and the prefill gain seen versus `1.0.0` comes from upstream 1.9.1. The table below is the historical `1.0.0` versus 1.9.0 comparison.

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

Same model weights and KV format: Qwen4-35B-A3B QAT 5.2-bit MLX (34.5 GiB), RadixArk DFlash2 (753 MiB), NVFP4 KV, 128K context, 24 GiB budget. Splash-fast changes only the engine path: QSA sparse attention, DFlash2 speculative decoding with target verification, M4 Metal kernels, SSD prefix cache and an OpenAI-compatible API.

---

## 🚀 Quick start

### 1. Download, verify and extract

```bash
VERSION=1.0.1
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
hf download Bill09219/Qwen4-35B-A3B-QAT-5.2bit-MLX --local-dir models/qat-5.2bit
hf download RadixArk/Qwen4-35B-A3B-Dflash2 --local-dir models/dflash2-radixark
```

Main model ≈ 34.5 GiB, draft ≈ 753 MiB. A ModelScope mirror is often faster from mainland China; verify hashes after downloading.

### 3. Serve

```bash
./python/bin/python3 -s -u install/launcher.py serve \
  --model local/qwen4-qat-5.2 \
  --model-dir "$PWD/models/qat-5.2bit" \
  --draft-model "$PWD/models/dflash2-radixark" \
  --language-only --offline \
  --host 127.0.0.1 --port 18800 \
  --max-memory 24G --max-context 128K \
  --kv-format nvfp4 --cached-states exact \
  --persistent-cache --cache-dir "$PWD/cache/splash" --max-cache-disk 24G \
  --served-model-name qwen4 --announce-served-name
```

The OpenAI-compatible API is then at `http://127.0.0.1:18800/v1` (model `qwen4`). For LAN access use `--host 0.0.0.0` and configure authentication (see [server configuration](docs/server.md)); Splash listens on loopback without authentication by default. Add `--lora DIR` to load a PEFT adapter. `--max-context 256K` / `272K` are manual experiments; keep 128K for daily work. `--persistent-cache` keeps the SSD prefix cache across restarts; the first cold request after a cache change pays a full prefill.

---

## 🗺️ Releases and versioning

Splash-fast uses independent semantic version numbers (`MAJOR.MINOR.PATCH`), not upstream Splash's version numbers.

- Current release: **`1.0.1`** (independent version, mapped to upstream Splash 1.9.1; `main` and `m4-air-qwen4`, with `1.0.0` as fallback)
  - Archive: `splash-1.0.1-arm64-macos26.tar.gz` (~135 MB, no model weights)
  - Release: [Releases](https://github.com/flying1574/splash-fast/releases) · [1.0.1](https://github.com/flying1574/splash-fast/releases/tag/1.0.1)
  - Archives are built and published by the `Splash-fast release` workflow (`.github/workflows/m4-air-release.yml`) from the tagged commit.
- Full map: [VERSIONS.md](VERSIONS.md) · [简体中文](VERSIONS.zh-CN.md) — our version ↔ upstream Splash base ↔ included PRs/fixes ↔ measured optimizations, plus the legacy `1.8.2-m4air.1`–`.4` lineage.
- Fallback: `1.0.0` is a standalone archive; there is no automatic downgrade.

---

## ⚠️ Limitations

- **One machine**: every number was measured on a single fanless M4 Air 32 GB, text-only (`--language-only`). No claims for other Macs, other models or vision.
- **Fanless variance**: 20–40% between sessions; small deltas need ABBA within one session. Figures labeled estimated in the benchmark repository are estimates, not end-to-end measurements.
- **Weights are separate**: model and draft weights (and their licenses) are not redistributed here.
- **Independent project**: not affiliated with or endorsed by Inco AI, and not an upstream Splash release. Please report regressions here; upstream Splash issues belong in [incoai/splash](https://github.com/incoai/splash/issues).

---

## 📚 Documentation and benchmarks

- Version map: [VERSIONS.md](VERSIONS.md) · [简体中文](VERSIONS.zh-CN.md)
- M4 Air tuning notes: [local-m4-air.md](docs/local-m4-air.md), [decode profile](docs/local-m4-decode-profile.md), [decode census](docs/local-m4-decode-census.md), [MoE acceptance](docs/local-m4-acceptance-moe.md)
- Release notes: [1.0.1](docs/release-notes/1.0.1.md), [1.0.0](docs/release-notes/1.0.0.md), and historical snapshots ([1.8.2-m4air.4](docs/release-notes/1.8.2-m4air.4.md), [1.8.2-m4air.3](docs/release-notes/1.8.2-m4air.3.md), [1.8.2-m4air.2](docs/release-notes/1.8.2-m4air.2.md), [1.8.2-m4air.1](docs/release-notes/1.8.2-m4air.1.md))
- Full benchmark story and deployment guide: [qwen4-35b-a3b-m4-32gb-bench](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench) ([splash-fast notes](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md) · [Plan A](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/plan-a-qat-splash.md))
- Engine documentation: [docs/README.md](docs/README.md)

---

## 📄 Origin and license

The engine source comes from upstream [Splash](https://github.com/incoai/splash) 1.9.1 (Apache-2.0), including the upstream PRs/fixes listed in [VERSIONS.md](VERSIONS.md) and default-off M4 measurement hooks; the original engine documentation is under `docs/`. This is an independently maintained repository and is not endorsed by upstream.

See [LICENSE](LICENSE) and [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES). Model and draft weights keep their own licenses.
