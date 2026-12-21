# Splash-fast

**面向 32GB 无风扇 MacBook Air M4、针对 Qwen4-35B-A3B 实测与调优的独立 Apple Silicon 推理引擎发行版。**

[![CI](https://github.com/flying1574/splash-fast/actions/workflows/ci.yml/badge.svg)](https://github.com/flying1574/splash-fast/actions/workflows/ci.yml)
[![Release](https://img.shields.io/badge/release-1.0.0-blue.svg)](https://github.com/flying1574/splash-fast/releases/tag/1.0.0)
[![License](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS%2026%20arm64-black.svg)](#快速开始release-100)
[![Measured on](https://img.shields.io/badge/measured%20on-MacBook%20Air%20M4%2032%20GB-0f172a.svg)](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench)

**English**: [README.md](README.md)

> **基于上游 [Splash](https://github.com/incoai/splash)（Inco AI）源码独立维护的项目。** 上游 Splash 是原始引擎、文档和桌面 App 的来源；本仓库不是 Inco AI 的官方发布。
> Splash-fast 只固定经过源码审查、CI 构建、本机 M4 GPU 单测和同机 A/B 验证的少量上游 PR，附带默认关闭的 M4 测量钩子，并使用独立的发布节奏和版本号。
> 当前发布：**`1.0.0`**（分支 `main` / `m4-air-qwen4`）——基于 Splash 1.8.2（`dc47951c`），包含 [VERSIONS.md](VERSIONS.md) 中列出的上游 PR 与修复。

## 为什么有这个项目

原版 Splash 已经能在 Apple silicon 上以 Qwen4-35B-A3B + DFlash2 运行。Splash-fast 只针对一个范围很窄、可反复测量的配置：

- **无风扇 MacBook Air M4**（10 核 GPU，32GB 统一内存）
- 引擎内存预算 **24 GiB**
- **QAT 5.2-bit MLX** 模型（34.5 GiB）
- **RadixArk DFlash2** 草稿
- **`nvfp4` KV**
- **128K** 上下文

只改引擎，不改模型权重、草稿权重、KV 格式、采样参数或启动参数。每一项改动都是上游 PR 或修复，经过源码核对、CI 构建、本机 M4 Metal 测试和同机 A/B。

## M4 Air 32GB 实测

测试机：13 英寸 MacBook Air，Apple M4，10 核 GPU，32GB 统一内存，无风扇。配置：Qwen4-35B-A3B `QAT 5.2-bit` MLX、RadixArk DFlash2、`nvfp4` KV、128K 上下文、24 GiB 预算、512 输出 token、`temperature=0`。

**官方 Splash 1.8.2 基线（每个尺寸 3 轮，取 TTFT/Decode 中位数）：**

| 输入 | 冷 TTFT | 冷 Decode | 热 TTFT | 热 Decode |
|---:|---:|---:|---:|---:|
| 8K | 22.29 s | 49.6 tok/s | 0.10 s | 51.3 tok/s |
| 16K | 53.38 s | 45.7 tok/s | 0.19 s | 48.5 tok/s |
| 32K | 121.69 s | 34.7 tok/s | 0.32 s | 34.1 tok/s |
| 64K | 259.94 s | 36.7 tok/s | 0.25 s | 31.2 tok/s |

在这个预算下，128K 冷 Prefill 约 7 分钟，256K 约 16 分钟。无风扇机器跨时段漂移有 20–40%，比较版本要在同一轮 ABBA 里比。完整表格、DFlash2 接受率、内存压力和原始 TSV 见 [实测仓库](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench)（[中文说明](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md) · [English](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/en/splash-fast-m4-air.md)）。

**`1.0.0` 相对官方 Splash 1.8.2 增加了什么、同机 A/B 测到了什么：**

| 改动集 | 含有的上游改动 | M4 Air 实测 |
|---|---|---|
| QSA 稀疏 Prefill | [PR #1233](https://github.com/incoai/splash/pull/1233)：per-part block list | 相对官方 1.8.2 冷 TTFT：32K **−5.2%**，64K **−5.9%** |
| 内核与 Decode PR 集 | [PR #1307](https://github.com/incoai/splash/pull/1307)、[#1245](https://github.com/incoai/splash/pull/1245)、[#1246](https://github.com/incoai/splash/pull/1246)、[#1200](https://github.com/incoai/splash/pull/1200)、[#1257](https://github.com/incoai/splash/pull/1257)、[#1224](https://github.com/incoai/splash/pull/1224)、[#1269](https://github.com/incoai/splash/pull/1269)、[#1215](https://github.com/incoai/splash/pull/1215) 子集 | 冷 TTFT：8K **−5.6%**、32K **−4.6%**、64K **−2.2%**；每轮验证周期均值 **−4.18%** |
| Decode 周期 | `ExpertStore` 64 槽暂存上限（`ceb56d0e`）、[PR #1308](https://github.com/incoai/splash/pull/1308)、内联 `BufferList`（`c9ada268`） | 每轮验证周期 **−3.01%**（12 组均值），同热态稳态轮 **−7.26%**；专家 SSD 读次 **−33.9%**；端到端 Decode **+3.23%** |
| QSA indexer 切片 | [PR #1333](https://github.com/incoai/splash/pull/1333) QSA 切片：64 行 block-indexer 评分、12-bit 两遍 Top-K、PLE Scratch 复用 | QSA block-indexer 内核 **−21% 至 −24%**；注意力层合计 **−3.9% 至 −13.1%**；输出摘要逐位一致；折算冷 TTFT **−0.4% 至 −1.1%** |

上游 `1.9.0` 和候选 `1.9.0-m4air.1-rc1` 也与 `1.8.2-m4air.4`（即 `1.0.0` 的前身）做过三方对照。同热态下每轮验证周期为 90.2 / 90.0 / 90.5 ms（Splash-fast 1.8.2 / 官方 1.9.0 / Splash-fast 1.9.0）：**没有可测收益**，所以 `1.0.0` 继续留在 Splash 1.8.2 基线。上游 1.9.0 还会把持久缓存格式升级、常驻专家从 9,421 降到 9,234。完整版本沿革、旧标签和逐步实测见 [VERSIONS.zh-CN.md](VERSIONS.zh-CN.md)；原始数据见 [实测仓库](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench)。

## 发布与分支

Splash-fast 使用独立的版本号（`主.次.修订`），不跟随上游 Splash 的版本号。每个版本对应的上游 Splash 基线和包含的 PR 记录在 [VERSIONS.zh-CN.md](VERSIONS.zh-CN.md)。

- 发布页：<https://github.com/flying1574/splash-fast/releases> —— 当前 **`1.0.0`**。
- 归档由 `Splash-fast release` 工作流（`.github/workflows/m4-air-release.yml`）从带标签的提交构建并发布。
- 当前：**`1.0.0`**（`main` 与 `m4-air-qwen4`）
  - 归档：`splash-1.0.0-arm64-macos26.tar.gz`（约 135 MB，不含模型权重）
  - SHA-256 与提交：见[发布页](https://github.com/flying1574/splash-fast/releases/tag/1.0.0)
- `m4-air-qwen4-1.9` 保留上游 1.9.0 实验（未采用）。
- 回退：旧版本都是独立归档，需手动切换，没有自动降级。

## 快速开始（1.0.0 发布版）

### 1. 下载、校验并解压

```bash
VERSION=1.0.0
curl -fLO "https://github.com/flying1574/splash-fast/releases/download/${VERSION}/splash-${VERSION}-arm64-macos26.tar.gz"
curl -fLO "https://github.com/flying1574/splash-fast/releases/download/${VERSION}/splash-${VERSION}-arm64-macos26.tar.gz.sha256"
test "$(tr -d '[:space:]' < "splash-${VERSION}-arm64-macos26.tar.gz.sha256")" = "$(shasum -a 256 "splash-${VERSION}-arm64-macos26.tar.gz" | awk '{print $1}')"
tar -xzf "splash-${VERSION}-arm64-macos26.tar.gz"
cd "splash-${VERSION}-arm64-macos26"
```

归档是自包含的 arm64 macOS 26 运行时（启动器、内置 Python、引擎和 Metal 库），不是 Homebrew bottle，不含模型权重。

### 2. 准备模型与草稿

```bash
python3 -m pip install -U "huggingface_hub[cli]"
mkdir -p models
hf download Bill09219/Qwen4-35B-A3B-QAT-5.2bit-MLX --local-dir models/qat-5.2bit
hf download RadixArk/Qwen4-35B-A3B-Dflash2 --local-dir models/dflash2-radixark
```

主模型约 34.5 GiB，草稿约 753 MiB。国内可用 ModelScope 镜像，下载后注意校验哈希。

### 3. 启动服务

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

启动后 OpenAI 兼容接口为 `http://127.0.0.1:18800/v1`（模型名 `qwen4`）。需要局域网访问时改为 `--host 0.0.0.0` 并配置鉴权（见 [server 文档](docs/server.md)）；Splash 默认只监听回环地址且无鉴权。加载 PEFT 适配器加 `--lora DIR`。`--max-context 256K` / `272K` 只作手动实验，日常保持 128K。`--persistent-cache` 让 SSD 前缀缓存在重启后仍然有效；缓存标识变化后的第一个冷请求需要完整 Prefill。

## 限制

- **独立项目**：与 Inco AI 无关，也不是官方 Splash 发布。问题请提到本仓库；上游 Splash 的问题请提到 [incoai/splash](https://github.com/incoai/splash/issues)。
- **单机数据**：所有数字都来自同一台无风扇 M4 Air 32GB，纯文本（`--language-only`）。不对其他 Mac、其他模型或视觉能力作声明。
- **无风扇波动**：跨时段 20–40%，小幅差异需要同轮 ABBA 才能判断。实测仓库里标为估算的数字是估算，不是端到端实测。
- **权重不随仓库分发**：模型和草稿权重及其许可证由各自仓库提供。
- **版本号**：`1.0.0` 是独立仓库的首个发布；上游基线和历史改动见 [VERSIONS.zh-CN.md](VERSIONS.zh-CN.md)。

## 文档与测评

- 版本映射：[VERSIONS.zh-CN.md](VERSIONS.zh-CN.md) · [English](VERSIONS.md) —— 本项目版本 ↔ 上游 Splash 基线 ↔ 包含的 PR ↔ 实测优化点。
- M4 Air 调优笔记：[local-m4-air.md](docs/local-m4-air.md)、[decode 剖析](docs/local-m4-decode-profile.md)、[decode 统计](docs/local-m4-decode-census.md)、[MoE 接受率](docs/local-m4-acceptance-moe.md)。
- 发布说明：[1.0.0](docs/release-notes/1.0.0.md)，以及历史快照（[1.8.2-m4air.4](docs/release-notes/1.8.2-m4air.4.md)、[1.8.2-m4air.3](docs/release-notes/1.8.2-m4air.3.md)、[1.8.2-m4air.2](docs/release-notes/1.8.2-m4air.2.md)、[1.8.2-m4air.1](docs/release-notes/1.8.2-m4air.1.md)）。
- 完整实测记录与部署指南：[qwen4-35b-a3b-m4-32gb-bench](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench)（[splash-fast 说明](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md) · [方案 A](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/plan-a-qat-splash.md)）。
- 上游文档：[docs/README.md](docs/README.md)。
- 许可证：[Apache-2.0](LICENSE)，第三方声明见 [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES)。模型权重保留各自许可证。

---

## 上游 Splash README

> 英文原版上游 README 见 [README.md](README.md)（从 `## Upstream Splash README` 开始）。上游 [incoai/splash](https://github.com/incoai/splash) 才是正式项目。
