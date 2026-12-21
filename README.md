# Splash-fast

**Independently maintained Apple Silicon inference-engine distribution for a 32 GB fanless MacBook Air M4 serving Qwen4-35B-A3B.**

[![CI](https://github.com/flying1574/splash-fast/actions/workflows/ci.yml/badge.svg)](https://github.com/flying1574/splash-fast/actions/workflows/ci.yml)
[![Release](https://img.shields.io/badge/release-1.0.0-blue.svg)](https://github.com/flying1574/splash-fast/releases/tag/1.0.0)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS%2026%20arm64-black.svg)](#quick-start-release-100)
[![Measured on](https://img.shields.io/badge/measured%20on-MacBook%20Air%20M4%2032%20GB-0f172a.svg)](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench)

**简体中文**: [README.zh-CN.md](README.zh-CN.md)

> **An independently maintained project derived from the upstream [Splash](https://github.com/incoai/splash) source code by Inco AI.** Upstream Splash remains the canonical project, and the original engine, documentation and desktop app come from `incoai/splash`; this repository is not an Inco AI release.
> Splash-fast keeps a small set of upstream pull requests verified on one **MacBook Air M4 32 GB**, adds default-off M4 measurement hooks, and maintains its own release schedule and version numbers.
> Current release: **`1.0.0`** on `main` / `m4-air-qwen4` — based on Splash 1.8.2 (`dc47951c`) plus the upstream PRs and fixes listed in [VERSIONS.md](VERSIONS.md).

## Why this project exists

Stock Splash already runs Qwen4-35B-A3B with DFlash2 on Apple silicon. Splash-fast targets one narrow, measured configuration: a **fanless MacBook Air (M4, 10-core GPU, 32 GB unified memory)** where the engine gets a **24 GiB** budget, a **34.5 GiB QAT 5.2-bit MLX** model, **RadixArk DFlash2**, **`nvfp4` KV** and **128K** context.

Splash-fast changes only the engine. Model weights, draft weights, KV format, sampling and launch flags match the official Splash 1.8.2 baseline. Every change is an upstream PR or fix that was source-audited, built by CI, tested on the M4's Metal GPU and A/B'd on the same machine.

## Measured on a MacBook Air M4 32 GB

Hardware: 13-inch MacBook Air, Apple M4, 10-core GPU, 32 GB unified memory, fanless. Setup: Qwen4-35B-A3B `QAT 5.2-bit` MLX, RadixArk DFlash2, `nvfp4` KV, 128K context, 24 GiB budget, 512 output tokens, `temperature=0`.

**Stock Splash 1.8.2 baseline (3 rounds per size; median TTFT and decode):**

| Input | Cold TTFT | Cold decode | Hot TTFT | Hot decode |
|---:|---:|---:|---:|---:|
| 8K | 22.29 s | 49.6 tok/s | 0.10 s | 51.3 tok/s |
| 16K | 53.38 s | 45.7 tok/s | 0.19 s | 48.5 tok/s |
| 32K | 121.69 s | 34.7 tok/s | 0.32 s | 34.1 tok/s |
| 64K | 259.94 s | 36.7 tok/s | 0.25 s | 31.2 tok/s |

Cold 128K runs take about 7 minutes and 256K about 16 minutes under this budget. The machine is fanless: repeated sessions drift 20–40%, so compare versions inside the same ABBA run, not across runs. Full tables, acceptance rates, memory and raw TSVs: [benchmark repository](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench) ([English](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md) · [简体中文](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md)).

**What `1.0.0` adds over stock Splash 1.8.2, and what the A/B measured:**

| Change set | Upstream changes | Measured on the M4 Air |
|---|---|---|
| QSA sparse prefill | [PR #1233](https://github.com/incoai/splash/pull/1233): per-part block lists | Cold TTFT vs official 1.8.2: 32K **−5.2%**, 64K **−5.9%** |
| Kernel and decode PRs | [PR #1307](https://github.com/incoai/splash/pull/1307), [#1245](https://github.com/incoai/splash/pull/1245), [#1246](https://github.com/incoai/splash/pull/1246), [#1200](https://github.com/incoai/splash/pull/1200), [#1257](https://github.com/incoai/splash/pull/1257), [#1224](https://github.com/incoai/splash/pull/1224), [#1269](https://github.com/incoai/splash/pull/1269), [#1215](https://github.com/incoai/splash/pull/1215) subset | Cold TTFT: 8K **−5.6%**, 32K **−4.6%**, 64K **−2.2%**; decode verify cycle mean **−4.18%** |
| Decode cycle | `ExpertStore` 64-place staging cap (`ceb56d0e`), [PR #1308](https://github.com/incoai/splash/pull/1308), inline `BufferList` (`c9ada268`) | Verify cycle **−3.01%** (12-pair mean), **−7.26%** at matched thermal state; expert SSD miss reads **−33.9%**; end-to-end decode **+3.23%** |
| QSA indexer slice | [PR #1333](https://github.com/incoai/splash/pull/1333) QSA slice: 64-row block-indexer scoring, 12-bit two-pass top-k, PLE scratch reuse | QSA block-indexer kernel **−21% to −24%**; attention total **−3.9% to −13.1%**; output digest identical; estimated cold TTFT **−0.4% to −1.1%** |

Upstream `1.9.0` and a `1.9.0-m4air.1-rc1` candidate were also compared against `1.8.2-m4air.4` (the release that became `1.0.0`). At matched thermal state the decode verify cycle was 90.2 / 90.0 / 90.5 ms (Splash-fast 1.8.2 / upstream 1.9.0 / Splash-fast 1.9.0): **no measurable gain**, so `1.0.0` remains on the Splash 1.8.2 base. Upstream 1.9.0 also changes the persistent cache format and lowers resident experts (9,421 → 9,234). Full lineage, legacy tags and per-step numbers are in [VERSIONS.md](VERSIONS.md); raw data is in the [benchmark repository](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench).

## Releases and branches

Splash-fast uses its own version numbers (`MAJOR.MINOR.PATCH`), independent of upstream Splash. Each version records its upstream Splash base, included upstream PRs and measured optimizations in [VERSIONS.md](VERSIONS.md).

- Releases: <https://github.com/flying1574/splash-fast/releases> — current **`1.0.0`**.
- Archives are built and published by the `Splash-fast release` workflow (`.github/workflows/m4-air-release.yml`) from the tagged commit.
- Current: **`1.0.0`** (`main` and `m4-air-qwen4`)
  - archive: `splash-1.0.0-arm64-macos26.tar.gz` (~135 MB, no model weights)
  - SHA-256 and commit: on the [release page](https://github.com/flying1574/splash-fast/releases/tag/1.0.0)
- `m4-air-qwen4-1.9` keeps the upstream 1.9.0 experiment (not adopted).
- Fallback: older releases are standalone tarballs; there is no automatic downgrade.

## Quick start (release 1.0.0)

### 1. Download, verify and extract

```bash
VERSION=1.0.0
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

## Limits

- **Independent project**: not affiliated with or endorsed by Inco AI, and not an upstream Splash release. Please report regressions to this repository; upstream Splash issues belong in [incoai/splash](https://github.com/incoai/splash/issues).
- **One machine**: every number was measured on a single fanless M4 Air 32 GB, text-only (`--language-only`). No claims for other Macs, other models or vision.
- **Fanless variance**: 20–40% between sessions; small deltas need ABBA within one session. Figures labeled estimated in the benchmark repository are estimates, not end-to-end measurements.
- **Weights are separate**: model and draft weights (and their licenses) are not redistributed here.
- **Versioning**: `1.0.0` is the first independent release; the upstream base and change history are tracked in [VERSIONS.md](VERSIONS.md).

## Documentation and benchmarks

- Version map: [VERSIONS.md](VERSIONS.md) · [简体中文](VERSIONS.zh-CN.md) — our version ↔ upstream Splash base ↔ included PRs ↔ measured optimizations.
- M4 Air tuning notes: [local-m4-air.md](docs/local-m4-air.md), [decode profile](docs/local-m4-decode-profile.md), [decode census](docs/local-m4-decode-census.md), [MoE acceptance](docs/local-m4-acceptance-moe.md).
- Release notes: [1.0.0](docs/release-notes/1.0.0.md), and historical snapshots ([1.8.2-m4air.4](docs/release-notes/1.8.2-m4air.4.md), [1.8.2-m4air.3](docs/release-notes/1.8.2-m4air.3.md), [1.8.2-m4air.2](docs/release-notes/1.8.2-m4air.2.md), [1.8.2-m4air.1](docs/release-notes/1.8.2-m4air.1.md)).
- Full benchmark story and deployment guide: [qwen4-35b-a3b-m4-32gb-bench](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench) ([splash-fast notes](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md) · [Plan A](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/plan-a-qat-splash.md)).
- Upstream documentation: [docs/README.md](docs/README.md).
- License: [Apache-2.0](LICENSE), with [third-party notices](THIRD_PARTY_NOTICES). Model weights keep their own licenses.

---

## Upstream Splash README

> The rest of this file is the upstream [incoai/splash](https://github.com/incoai/splash) README, kept for reference. For the Splash-fast release above, use the quick start above; upstream instructions refer to upstream releases and the app.

**A local inference engine for Apple silicon, built around the model.**

Splash runs coding agents and OpenAI or Anthropic compatible applications on
one Mac. It combines [DFlash 2](https://inco.ai/blog/dflash2/) speculative
decoding, specialized Metal kernels, and automatic memory planning, with
vision, tool calling, and a built-in chat page.
It reuses cached prefixes and batches concurrent requests automatically.

## Quick start

[Download the Splash desktop app](https://github.com/incoai/splash/releases/latest/download/Splash.dmg)
for an Apple M3 or newer on macOS 26.4 or later, open the disk image and drag
Splash into Applications.

Install the CLI with [Homebrew](https://brew.sh) and start a model:

```bash
brew install incoai/tap/splash
splash serve --model unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M
```

The first run downloads the model and its matching draft. Later starts reuse
both. See [storage requirements](docs/server.md#model-storage).

Once it prints `Ready`, leave this terminal open. Open <http://127.0.0.1:8000>
in your browser, or run an installed coding agent from another terminal:

```bash
splash opencode    # or: splash claude / splash codex / splash hermes / splash pi
```

For a server started with another `--port`, pass the same `--port` to the agent.

Press Ctrl+C in the server terminal to stop Splash.
For LM Studio Bionic, follow its [Splash setup guide](https://lmstudio.ai/blog/splash-engine).

## Use the API

OpenAI Chat Completions, Responses and Completions, and Anthropic Messages,
with streaming, tool calls, JSON Schema output, and base64 images and PDFs:

```bash
curl http://127.0.0.1:8000/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{
    "model": "unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M",
    "messages": [{"role": "user", "content": "Explain speculative decoding in one sentence."}]
  }'
```

Reasoning follows the model’s default. In Chat, use `"reasoning_effort": "none"`
to disable it on models with a thinking switch. Flint decides for itself, and
Inkling-2-Mini may still reason briefly. In Anthropic Messages, use `thinking`.

[Reasoning settings](docs/server.md#default-reasoning-effort) ·
[Tool calls](docs/api.md#tool-calls) ·
[API details](docs/api.md)

## Models

Splash automatically selects a matching DFlash2 draft for each model below.

| Model | GGUF example | MLX example |
| --- | --- | --- |
| Qwen4-35B-A3B | [`unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_M`](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/main) | [`mlx-community/Qwen4-35B-A3B-4bit`](https://huggingface.co/mlx-community/Qwen4-35B-A3B-4bit/tree/main) |
| Qwen3.8-27B | [`unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M`](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/tree/main) | [`mlx-community/Qwen3.8-27B-4bit`](https://huggingface.co/mlx-community/Qwen3.8-27B-4bit/tree/main) |
| Qwen3.6-35B-A3B | [`unsloth/Qwen3.6-35B-A3B-GGUF:UD-Q4_K_M`](https://huggingface.co/unsloth/Qwen3.6-35B-A3B-GGUF/tree/main) | [`mlx-community/Qwen3.6-35B-A3B-4bit`](https://huggingface.co/mlx-community/Qwen3.6-35B-A3B-4bit/tree/main) |
| Qwen3.5-122B-A10B (including Ornith-1.5-122B) | [`unsloth/Ornith-1.5-122B-GGUF:UD-Q4_K_XL`](https://huggingface.co/unsloth/Ornith-1.5-122B-GGUF/tree/main) | [`ornith-ai/Ornith-1.5-122B-MLX-4bit`](https://huggingface.co/ornith-ai/Ornith-1.5-122B-MLX-4bit/tree/main) |
| Qwen3.8-Flash-Next | [`ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF:Q2_0`](https://huggingface.co/ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF/tree/main) | [`mlx-community/Qwen3.8-Flash-Next-4bit`](https://huggingface.co/mlx-community/Qwen3.8-Flash-Next-4bit/tree/main) |
| Flint | [`unsloth/flint-GGUF:UD-Q4_K_XL`](https://huggingface.co/unsloth/flint-GGUF/tree/main) | [`mlx-community/flint-mixed-3-4bit`](https://huggingface.co/mlx-community/flint-mixed-3-4bit/tree/main) |
| Inkling-2-Mini | [`unsloth/Inkling-2-Mini-GGUF:UD-Q4_K_M`](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF/tree/main) | [`mlx-community/Inkling-2-Mini-4bit`](https://huggingface.co/mlx-community/Inkling-2-Mini-4bit/tree/main) |

Use `--model OWNER/REPO:VARIANT` to select a GGUF variant.

- **Weights** · Splash also supports compatible [AWQ, GPTQ, AutoRound and compressed-tensors](docs/models.md#integer-targets)
  checkpoints, [block-scaled FP8](docs/models.md#fine-grained-fp8-targets), MXFP4, MXFP8, NVFP4 and [BF16/F16](docs/models.md#16-bit-weights).
  Qwen4-35B-A3B also loads [oQh v2](docs/models.md#oqh-v2) checkpoints.
- **[LoRA](docs/models.md#lora-adapters)** · Add `--lora DIR` to apply a PEFT adapter without changing the base weights.
- **[Mac app](docs/package.md#desktop-app)** · Open **…** next to a model to choose a chat template or load a LoRA adapter
  or DFlash2 draft from disk or Hugging Face.

[All supported formats](docs/models.md#upstream-model-loading) ·
[Models tested on 24 GB Macs](docs/performance.md#smaller-ggufs-on-24-gb-macs)

To serve local files offline, point Splash at a GGUF file or model directory:

```bash
splash serve --model local/qwen \
  --model-dir /models/Qwen3.8-27B-GGUF/Qwen3.8-27B-UD-Q4_K_M.gguf \
  --draft-model /models/Qwen3.8-27B-DFlash2
```

This prepares local files without contacting the Hub; `--model` is the name
reported by the API. Omit `--draft-model` to use the family's draft from the
Hub cache, or add `--mmproj /models/mmproj-BF16.gguf` for a GGUF's vision.
See [local model files](docs/models.md#local-model-files) for details.

## Settings

Splash sizes memory and context automatically. Qwen4 supports up to 1,048,576
tokens when memory permits. To override a setting, pass it to `splash serve`.

| Option | Purpose |
| --- | --- |
| `--max-memory 28G` | Cap Metal memory use. |
| `--idle-release off` | Keep the model loaded while idle (default timeout: 10m). |
| `--max-context 100K` | Set the context limit. |
| `--language-only` | Skip vision and serve text only. |
| `--kv-format bf16` | Use BF16 KV cache (Qwen4: also `nvfp4`). Default: INT8. |
| `--state-format bf16` | Use BF16 recurrent states, half the size. Default: FP32. |
| `--cached-states exact` | Cache recurrent states unquantized. Default: INT8. |
| `--activations bf16` | Use BF16 activations. |
| `--disable-ane` | Prefill on the GPU alone. |
| `--max-cache-disk 16G` | Cap the SSD cache (auto: up to 32 GiB). Use `0` to disable. |
| `--persistent-cache` | Keep the SSD cache across restarts. Off by default. |

Qwen4-35B-A3B and Inkling-2-Mini default to BF16 activations. Other models
use `auto`. Eligible models use the Neural Engine for prefill when faster.

The server listens on localhost without authentication by default. For LAN
access, authentication, browser apps on other origins, and other options, see
[server configuration](docs/server.md#server-configuration) or
`splash serve --help`.
[KV precision](docs/server.md#kv-cache-precision) ·
[SSD cache](docs/server.md#ssd-cache) ·
[Advanced memory settings](docs/server.md#memory-and-context)

## Performance

Selected SPEED-Bench coding prompts over HTTP on M5 Pro:

- **Splash 1.0** measured the 35B and 27B on a 16-core GPU with 48 GB. Ratios are against the next-fastest engine in the launch benchmark.
- **Splash 1.4.0** measured Flash-Next Q2_0 on a 20-core GPU with 64 GB. Ratios are against Strata serving the same GGUF.

| Metric | Qwen3.6-35B-A3B | Qwen3.8-27B | Qwen3.8-Flash-Next |
| --- | ---: | ---: | ---: |
| Decode · short prompt | 210 tok/s (1.7×) | 74 tok/s (2.0×) | 95 tok/s (1.3×) |
| Prefill · 32K prompt | 2,011 tok/s (1.3×) | 363 tok/s (1.2×) | 1,312 tok/s (1.3×) |
| Cached time to first token · 32K replay | 123 ms (6.6×) | 282 ms (7.3×) | 171 ms (212×) |
| Aggregate decode · 4 concurrent short prompts | 357 tok/s (2.0×) | 170 tok/s (3.9×) | 171 tok/s (2.4×) |

[Launch benchmarks](https://inco.ai/blog/splash/) ·
[Flash-Next benchmark](https://github.com/incoai/splash/releases/tag/1.4.0) ·
[Run benchmarks locally](docs/validate.md#local-benchmarks) ·
[Compare engines on your Mac](docs/validate.md#speed-against-other-engines)

### GGUF against llama.cpp

Same Unsloth UD-Q4_K_M weights on Metal. Decode speed in tok/s:

| Model | Engine | M5 Pro, 20-core GPU | M3 Max, 40-core GPU |
| --- | --- | ---: | ---: |
| 27B | llama.cpp | 16 | 17 |
| | llama.cpp with MTP | 27 | 20 |
| | **Splash** | **74** | **92** |
| 35B-A3B | llama.cpp | 69 | 66 |
| | **Splash** | **175** | **209** |

That is **2.5–3.2×** as fast on the 35B and **4.5–5.3×** on the 27B
(**2.7–4.6×** against MTP).

**Closely matches llama.cpp's predictions.**

| Next-token agreement ↑ | 27B | 35B-A3B |
| --- | ---: | ---: |
| llama.cpp: CPU vs. GPU | 97.8% | 96.5–96.9% |
| llama.cpp: single-token vs. batched | 99.65–99.75% | 97.95% |
| **Splash vs. llama.cpp** | **99.30–99.45%** | **97.83–98.14%** |

The next-token comparison used BF16 KV and `--disable-ane`.
[Benchmark details](docs/performance.md#gguf-against-llamacpp)

## Design

Each supported model pairs a trained DFlash2 draft with Metal kernels for its
shapes. The runtime, scheduler, cache, and API are shared. Weights are
converted to the kernels' layouts as they load, with no copy on disk; kernels
ship precompiled, with no Xcode or local tuning required.
[How Splash works](https://inco.ai/blog/splash/)

## More

- [What’s new in Splash 1.8.2](docs/release-notes/1.8.2.md)
- [Documentation](docs/README.md): configuration, API, internals, building, and testing.
- [Issues and feedback](https://github.com/incoai/splash/issues)
- [Apache-2.0](LICENSE). GGUF kernels include MIT-licensed material from
  llama.cpp; see [third-party notices](THIRD_PARTY_NOTICES). Model weights keep their own licenses.
