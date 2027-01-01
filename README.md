<div align="center">

<img src="assets/logo.svg" alt="Splash-fast Logo" width="128" height="128" />

<h1>Splash-fast</h1>

<p><strong>MacBook Air M4 32 GB 上的本地 Qwen4-35B-A3B 推理引擎</strong></p>

<p>
  面向 32 GB 无风扇 MacBook Air M4，聚焦 Qwen4-35B-A3B 的 Metal 推理路径。<br />
  当前默认配置：Unsloth UD-Q4_K_XL（GGUF）+ RadixArk DFlash2 草稿 + NVFP4 KV + 24 GiB 预算 + 128K 上下文。
</p>

<p>
  <a href="https://github.com/flying1574/splash-fast/releases"><strong>发布版本 1.1.5</strong></a>
  &nbsp;·&nbsp;
  <a href="#-实机性能"><strong>实机性能</strong></a>
  &nbsp;·&nbsp;
  <a href="#-上游对比"><strong>与上游对比</strong></a>
  &nbsp;·&nbsp;
  <a href="#-快速开始"><strong>快速开始</strong></a>
  &nbsp;·&nbsp;
  <a href="VERSIONS.zh-CN.md"><strong>版本映射</strong></a>
  &nbsp;·&nbsp;
  <strong>简体中文</strong> / <a href="README_EN.md">English</a>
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

<img src="assets/cover_1920x1080.png" alt="Splash-fast 封面" width="100%" />

</div>

---

## ✨ 为什么选择 Splash-fast？

**一切以这台 M4 Air 的实测为准。** 引擎层只保留在同一模型、同一 KV、同一预算下经 ABBA 确认的改动；模型可以换，换模型后重新实测。

| 维度 | 说明 |
| :--- | :--- |
| 🎯 **目标明确** | 只服务一台机器：无风扇 MacBook Air M4（10 核 GPU / 32 GB）、24 GiB 引擎预算、RadixArk DFlash2、NVFP4 KV、128K 上下文；当前默认模型是 Unsloth UD-Q4_K_XL，此前是 QAT 5.2-bit MLX |
| 📏 **同机 A/B** | 每个改动集都按 ABBA 顺序测冷/热请求，长上下文用内核对等验证，并记录接受率、内存压力与热状态 |
| 🧯 **升级说明** | 1.0.x / 1.1.x（对应上游 1.9.1 / 1.9.2）采用持久缓存格式 v3（RoPE 修正），旧的 23–25G v2 缓存不再复用，首次长会话需重建；上游 1.9.2（`1.1.2`）会先清空一次持久缓存，1.1.1 的缓存也不复用。`1.1.3` 在 `1.1.2` 上加入 PM1 Copy Drafting，不改变缓存格式；`1.1.4` 合并上游 Splash 1.9.3（Glimmer/Pixtral 支持、Qwen GDN FP32 对齐、专家预取、SSD 缓存加密），持久缓存会重建一次；模型权重、草稿权重、KV 格式不变；`1.1.5` 在 1.1.4 上加入上游 PR #1633（Streamed MoE Chained Execution），不改变缓存/权重/KV 格式 |
| 🔍 **结果透明** | 原始 TSV、方法、失败实验和 1.9.0 对照都在[实测仓库](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench)公开 |
| 🧩 **版本可追溯** | 当前独立版本 `1.1.5`（基于 `1.1.4` / 上游 Splash 1.9.3 + PR #1633，保留 PM1 Copy Drafting、M4 Air 调优与默认关闭的 ANE GDN Prefill；`1.1.4` / `1.1.3` / `1.1.2` / `1.1.1` / `1.0.1` 保留回退），每一版对应的上游基线、包含的改动和实测结果见 [VERSIONS.zh-CN.md](VERSIONS.zh-CN.md) |

---

<a id="performance"></a>
## 📊 实机性能

测试平台：MacBook Air M4，10 核 GPU，32 GB 统一内存，无风扇。所有数据：RadixArk DFlash2、NVFP4 KV、24 GiB 预算、512 输出 token、`temperature=0`。**模型分两段**：第 0 节是当前默认的 Unsloth UD-Q4_K_XL；第 1–3 节及图 1–4 是更换模型前用 QAT 5.2-bit MLX 测的历史数据，两组数字不能直接相比。

### 0.0 当前默认：Splash-fast 1.1.5 — 1.1.4 + PR #1633 Chained MoE（2027-01-01）

`1.1.5` 在 `1.1.4`（完整合并上游 Splash 1.9.3、PM1 Copy Drafting、M4 Air 调优、默认关闭的 ANE GDN Prefill、Glimmer/Pixtral 支持）之上加入上游 [PR #1633](https://github.com/incoai/splash/pull/1633)：对 `MOE_TILES_ALL` / `MOE_TILES_RESIDENT` / `MOE_TILES_LOADED` 全部启用 Streamed MoE Chained Execution。`1.1.4` 的持久缓存重建、Glimmer/Pixtral、GDN FP32 对齐等说明保持不变；`1.1.5` 不改变缓存、权重或 KV 格式。

本机 ABBA（1.1.4 vs 1.1.5；8K/32K/64K 各 1 轮冷/热，512 输出，`temperature=0`，128K/24G/nvfp4/RadixArk DFlash2，ANE off，每遍独立服务/缓存）：

| 输入 | 冷 Decode 1.1.4 → 1.1.5 | 冷变化 | 热 Decode 1.1.4 → 1.1.5 | 热变化 |
|---:|---:|---:|---:|---:|
| 8K | 42.20 → 50.50 tok/s | **+19.7%** | 52.35 → 55.70 tok/s | +6.4% |
| 32K | 43.40 → 47.10 tok/s | **+8.5%** | 44.85 → 38.40 tok/s | −14.4% |
| 64K | 47.50 → 50.30 tok/s | **+5.9%** | 39.40 → 48.90 tok/s | +24.1% |

冷 TTFT：8K 20.13 → 20.39 s、32K 82.03 → 84.77 s、64K 169.43 → 176.62 s（热漂移内，需复测）；`--verify-rows all` 下输出与 1.1.4 逐字一致。详细记录见[实测仓库 3.15 节](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md)。

以下 `1.1.3` 的 PM1 Copy Drafting 实测数据保留为基线（`1.1.3` 可用 `SPLASH_PROFILE=m4air113` 回退）：

`1.1.3` 在 `1.1.2`（上游 Splash 1.9.2）之上加入来自 Sparrow 的 **PM1 Change-Tracking Copy-Drafting**（`SPLASH_COPY_TRACK=0/1/2`，默认 `2`），不改变模型权重、KV 格式或持久缓存格式；`1.1.2` 保留为 `SPLASH_PROFILE=m4air112` 回退。PM1 主要提升**高复制比例的编码编辑**（重命名、局部补丁、逐字重写）；推理 token 占主导的任务收益会缩小。

本机 ABBA（`SPLASH_COPY_TRACK=0` vs `2`；纯重命名代码任务，2980 字符，6 遍独立启动/缓存，`temperature=0`，`max_tokens=1800`，128K/24G/nvfp4/RadixArk DFlash2）：

| 配置 | Decode tok/s（3 次） | 均值 | 接受率均值 | 最终输出 |
|---|---:|---:|---:|---|
| `SPLASH_COPY_TRACK=0` | 91.50 / 91.48 / 91.12 | 91.37 | 77.3% | 6/6 完全一致（2980 字符） |
| `SPLASH_COPY_TRACK=2` | 104.95 / 113.68 / 104.78 | 107.80 | 85.7% | 同上 |

- 平均 Decode **+18.0%**，中位数 **+14.7%**；最低 on（104.78）仍比最高 off（91.50）高 **+14.5%**；6 次均 `finish=stop`，输出哈希一致。
- 较早 4 遍 ABBA 同类任务（3293 字符）：平均 **95.86 → 115.71 tok/s（+20.7%）**，接受率 **78.7% → 92.3%**，最终输出 4/4 一致。
- 通用 8K 标准基准单轮对照：冷/热 Decode 56.6 → 56.9 / 60.5 → 61.5 tok/s，无回归；Prefill 代码未改，冷 TTFT 单轮差约 1 s 属热漂移。
- `--verify-rows all` 下同一配置输出可重复；off/on 最终代码内容一致，隐藏 reasoning 在近 tie 处可有措辞差异。`--verify-rows auto` 下隐藏 reasoning 长度会波动，但最终输出一致。
- 原始记录见[实测仓库 3.12 节](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md)。

### 0.1 1.1.2 基线：Unsloth UD-Q4_K_M + Splash-fast 1.1.2（2026-12-27，3 轮）

模型 [`unsloth/Qwen4-35B-A3B-GGUF`](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF) 的 `UD-Q4_K_M` 两个分片（约 35 GB）；8K/32K/64K 用默认 128K 上下文，128K 输入（131,651 tokens 超过 128K 上下文的 131,071 输入上限）用 256K 上下文。`1.1.2-rc.1`（与 `1.1.2` 引擎代码相同）每档 3 轮冷/热请求，TTFT、Decode、接受率为中位数，Prefill 为 3 轮均值：

| 输入 | 冷 TTFT | 冷 Prefill | 冷 Decode | 冷接受率 | 热 TTFT | 热 Decode |
|---:|---:|---:|---:|---:|---:|---:|
| 8K | 18.15 s | 459 tok/s | 55.2 tok/s | 0.574 | 0.11 s | 57.4 tok/s |
| 32K | 76.48 s | 431 tok/s | 48.7 tok/s | 0.473 | 0.23 s | 49.5 tok/s |
| 64K | 159.70 s | 409 tok/s | 49.8 tok/s | 0.577 | 0.20 s | 55.4 tok/s |
| 128K | 358.37 s | 375 tok/s | 44.7 tok/s | 0.533 | 0.28 s | 44.8 tok/s |

- 波动：冷 Decode 8K 49.1–66.2、32K 47.8–56.2、64K 49.8–53.2、128K 43.2–48.0 tok/s，主要随 DFlash2 接受率变化。
- 热状态：8K/32K 全程 `nominal`，64K 中段 `nominal → fair`，128K 全程 `fair`；历史 1.0.1 数据从 8K 起就是 `fair`，所以与 1.0.1 的差值包含热状态差异。
- 与 `1.1.1` 的同热态 ABBA（8K/32K，顺序 `1.1.1 → 1.1.2-rc.1 → 1.1.2-rc.1 → 1.1.1`，每遍清缓存）：8K 冷 TTFT 对称均值 **20.93 vs 21.66 s**，32K **91.95 vs 90.45 s**，Prefill 400 vs 385 / 359 vs 365 tok/s，差异在无风扇热漂移与接受率波动内；**上游 1.9.2 在本机 BF16 Prefill 下没有可测的单请求提速**，升级价值是上游修复/功能更新并保留 ANE。见[实测仓库第 3.11 节](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md)。
- 内存：128K 上下文常驻路由专家 **9,460 / 10,240**（92%），256K 上下文 **9,407 / 10,240**（91%），PLE 10,986 MiB 走 SSD；请求压力约 14–18%，swap 约 215 MiB，`system_pressure` normal。
- ANE 快速验证（`1.1.2-rc.1`，每模式一次 8K 冷请求）：off 17.68 s → P1 16.42 s（−7.1%）→ P3 14.51 s（−17.9%）；P3 `/status` `ane_gdn` 为 `state: on`、`pipelined: true`、全部命令走流水线、0 次重算；默认仍关闭。
- 调优参数（同轮 ABBA，均无可测收益，保持默认）：`--expert-file-cache on`（关闭时专家命中率已 99.7%）、PR #1417 Hyper-Connection register tile（每周期 GPU 时间 70.47 → 70.92 ms）。`--verify-rows auto`（默认）在专家流式时输出不逐次一致，比较两个版本的输出需用 `--verify-rows all`。
- 只测了速度和 4/4 功能烟测，未做完整 Coding / Agent 质量回归。原始 TSV：[实测仓库 results/](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/tree/main/results)。历史 1.0.1 三轮数据保留在[方案 A 文档](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/plan-a-qat-splash.md)。

### 0.2 版本 `1.1.2`：合并上游 Splash 1.9.2（2026-12-27）

- 在 `1.1.1`（1.0.1 引擎 + 默认关闭的 ANE GDN Prefill）之上合并上游 Splash 1.9.2（`9b9c018a`）：Qwen4 与 Muse Glimmer 的 Prefill/Decode 内核调整、更广的 INT8 Prefill 权重条件、长请求/视觉塔内存让给流式专家、M3/M4 上的 Q6_K/Q3_K/NVFP4 解码加速、会话恢复与 API 更新；ANE split 针对 1.9.2 强制单遍 prefill 命令，使 P3 流水线覆盖整个命令。
- 本机 `--activations auto` 启动日志仍为 `bf16 throughout for this model on this GPU`（M4 不走 INT8 Prefill）。
- 代价/变化：上游 1.9.2 **会先清空一次持久缓存**，`1.1.1` 的缓存也不复用；temperature 0 输出不保证与 1.9.1 逐位一致；`/status` `schema_version` 9；首次启动可能编译 GPU 内核达两分钟。
- 回退：`1.1.1`（`SPLASH_PROFILE=m4air111`）、`1.0.1`（`m4air101`）、`1.0.0`（`m4air100`）。

### 0.3 版本 `1.1.1`：ANE GDN Prefill（2026-12-24，Unsloth UD-Q4_K_M 测得）

`1.1.1` 在 `1.0.1` 的引擎上加入可选的 Neural Engine Prefill：Qwen4 的 30 个 GDN 输入投影（Q8_0）交给 ANE 计算，默认关闭，用环境变量开启：

| 设置 | 作用 | 8K 冷 TTFT | 32K 冷 TTFT |
|---|---|---:|---:|
| 不设（默认） | 与 `1.0.1` 相同，`--verify-rows all` 下输出逐位一致 | 19.95 s | 94.48 s |
| `SPLASH_ANE_GDN=1` | P1：GDN 投影在 ANE 上算，GPU 等它完成 | 18.02 s（−9.7%） | 82.18 s（−13.0%） |
| `SPLASH_ANE_GDN=1 SPLASH_ANE_GDN_PIPELINE=1` | P3：同一层的多个 chunk 交错，ANE 时间藏在 GPU 工作后面 | 17.51 s（**−12.2%**） | 75.52 s（**−20.1%**） |

- 数据来自干净环境下同一二进制的三方对称对照；Decode 不变，ANE 不参与 Decode。
- 代价：ANE 程序约占 245 MiB，常驻 KV 从 159,744 降到 114,688 tokens；输出与关闭时不逐位相同（ANE 用 fp16，相对误差约 3.4e-4）。
- 稳定性：外置盘 40 Gb/s 下 30 分钟 Agent 测试 P3 232/232；读盘压满、72% 的 ANE 命令走流水线时 P3 86/87、ANE 关 75/75，没有 ANE 重算。
- 目标不满足条件（非 Qwen4 GGUF、GDN 投影不是 Q8_0）或 ANE 程序起不来时，引擎记录原因并留在 GPU 上；`/status` 的 `ane_gdn.state` 为 `on` 才表示已启用。ANE 走的是私有接口，macOS 升级后可能失效。
- 详见 [发布说明](docs/release-notes/1.1.1.md) 与实测仓库的 [ANE 设计与实测](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/ane-prefill-design.md)。

### 1. 版本 `1.0.1`（对应上游 Splash 1.9.1，2026-12-22；QAT 5.2-bit 测得）

- 基于官方 Splash 1.9.1（`4250b866`），只保留默认关闭的 M4 测量钩子；不包含 PR #1308（rc1 实测没有 Prefill 增益，且 Decode/接受率不稳）。
- 相对 `1.0.0`：方案 A 的 8K/32K/64K/128K 冷 TTFT 中位数分别约 **−12.9% / −10.2% / −8.9% / −7.2%**（来自 1.9.1 候选对 1.0.0 的 ABBA，主要由上游 1.9.1 的 Prefill/prefix 改动贡献）。
- 相对官方 1.9.1：128K 三轮同热态 ABBA 冷 TTFT 中位数 **400.38 s vs 410.69 s**、冷 Prefill **329 vs 321 tok/s**、冷 Decode **35.3 vs 36.3 tok/s**、冷接受率 **0.369 vs 0.363**；差异在无风扇热漂移内，没有独立增益。
- 代价：持久缓存格式 v3，旧的 v2 缓存需重建一次；常驻路由专家 **9,300 vs 9,368 / 10,240**；输出与 1.8.2 不逐位一致。
- 下面的图 1–2 展示 `1.0.0` 时期的基线/优化阶梯；`1.0.1` 的数据见上方与 [发布说明](docs/release-notes/1.0.1.md)。候选预发布标签 `1.9.1-m4air.1-rc1/rc2` 仅作为构建快照，正式发布统一记为 `1.0.1`。

### 2. M4 Air 基线与优化阶梯（历史，QAT 5.2-bit）

<p align="center">
  <img src="assets/benchmarks/01_m4air_baseline.png" alt="M4 Air 基线：官方 Splash 1.8.2 的冷 TTFT 与 Decode" width="100%" />
</p>

<p align="center">
  <img src="assets/benchmarks/02_optimization_ladder.png" alt="Splash-fast 1.0.0 逐步优化与同机 A/B 结果" width="100%" />
</p>

- 128K 冷 Prefill 约 7 分钟，256K 约 16 分钟；日常保持 128K，256K / 272K 只作手动实验。
- 无风扇机器跨时段漂移 20–40%，所有版本差异都必须在同一轮 ABBA 内比较。热状态、内存压力、接受率和原始 TSV 见[实测仓库](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md)。

### 3. 与上游 1.9.0 的三方对照（历史，QAT 5.2-bit）

<p align="center">
  <img src="assets/benchmarks/03_threeway_vs_upstream.png" alt="Splash-fast 1.0.0 与上游 Splash 1.9.0 的三方对照" width="100%" />
</p>

---

## 🔍 上游对比

> **版本说明：上游没有发布 1.8.3。** Splash 官方 tag 从 **1.8.2**（2026-12-14，`dc47951c`）跳到 **1.9.0**（2026-12-20，`5ec5eb71`），随后发布 **1.9.1**（`4250b866`）与 **1.9.2**（`9b9c018a`）。当前独立版本 **`1.1.3` 基于 `1.1.2`（对应上游 Splash 1.9.2）并合入 Sparrow 的 PM1 Copy Drafting**（`1.1.1` 的 1.9.1 引擎与默认关闭的 ANE GDN Prefill + 上游 1.9.2）。同热态 ABBA 显示 `1.1.2-rc.1` 与 `1.1.1` 在 8K/32K 上无稳定差异（冷 TTFT 对称均值 20.93 vs 21.66 / 91.95 vs 90.45 s），本机没有可测的 1.9.2 单请求提速；单臂三轮绝对值 18.15 / 76.48 / 159.70 / 358.37 s 主要受热状态影响（见上）。`1.0.1` 与官方 1.9.1 在方案 A 128K 三轮同热态测试中基本等价，之前对 `1.0.0` 的 Prefill 提升来自上游 1.9.1。下表保留 `1.0.0` 时期对 1.9.0 的历史对照，测试模型为 QAT 5.2-bit。

| 维度 | 上游 Splash 1.8.2 | 上游 Splash 1.9.0 | Splash-fast 1.0.0 |
| :--- | :--- | :--- | :--- |
| **基线提交** | `dc47951c`（2026-12-14） | `5ec5eb71`（2026-12-20，比 1.8.2 多 41 个提交） | 1.8.2 + 选定上游 PR/修复 |
| **M4 Air 实测** | 作为基线；冷 TTFT 与 Decode 周期均未优化（1.0.0 的逐步 A/B 见上图） | 三方 ABBA 同热态验证周期 90.0 ms；与 1.0.0 的 90.2 ms **无单请求差异** | 同热态 90.2 ms；逐步实测提升见上图 |
| **持久缓存** | 格式 v2 | 格式 **v3**（RoPE 修正导致，切换需重建 23G 缓存） | 格式 **v2**（无需重建） |
| **常驻路由专家** | — | 默认按并发规划内存，9,421 → **9,234** / 10,240（限制并发为 1 时 9,298） | 9,421 / 10,240（1.0.0 实测） |
| **优点** | 稳定；上游基线；缓存与既有部署兼容 | 完整的内核更新（投影行感知、GDN/注意力分块、M3/M4 8 行对齐）、稀疏 Decode 工作区分配、RoPE 频率修正、压缩前缀索引、并发上限 64；新功能与正确性修复更多 | 只含在 M4 Air 上实测确认有效或安全的改动：QSA 稀疏 Prefill、Decode 周期、专家 SSD 读取、QSA indexer；缓存格式不变；默认关闭的 M4 测量钩子；持续 M4 Air 实机回归 |
| **缺点** | 冷 Prefill 和 Decode 周期均未优化 | 在这台 M4 Air 单请求场景**没有可测提速**；缓存格式升级带来重建成本；常驻专家减少；求和顺序变化导致输出不与 1.8.2 逐位一致 | 仍基于 1.8.2：没有 1.9.0 的 RoPE 频率修正、稀疏 Decode 工作区、压缩前缀索引等上游新特性；目前只验证了这台 M4 Air 的纯文本单请求路径 |
| **建议** | 作为原版基线或回退 | 适合大内存、多并发或需要最新上游修复的场景；待上游发布 1.9.x 后再在本机复测 | **M4 Air 32GB 日常默认**：128K 上下文，追求稳定与实测收益 |

**结论：** 1.9.0 不是没有进步，而是它的进步在这台无风扇 M4 Air 的单请求工作负载上没有转化为墙钟收益，却带来了 23G 缓存重建和常驻专家减少的代价。1.0.0 选择继续留在 1.8.2 的稳定基线上，把已经验证的 4 组改动固化下来；等上游发布后续 1.9.x 版本再重新对比。

---

## 🧱 架构

<p align="center">
  <img src="assets/benchmarks/04_architecture.png" alt="Splash-fast 1.0.0 架构与版本来源" width="100%" />
</p>

引擎读取 MLX safetensors 与 GGUF 两种权重：当前默认 Unsloth UD-Q4_K_XL GGUF（约 36.6 GB），此前为 QAT 5.2-bit MLX（34.5 GiB）；草稿 RadixArk DFlash2（753 MiB）、NVFP4 KV、128K 上下文、24 GiB 预算不变。Splash-fast 只改引擎执行路径：QSA 稀疏注意力、DFlash2 投机解码与 Target 验证、M4 Metal 内核、SSD 前缀缓存，以及通过 OpenAI 兼容 API 对外提供服务。上图标注的 1.0.0 来源结构仍适用于 1.1.3 的引擎层；1.1.3 另外加入了来自 Sparrow 的 PM1 Copy Drafting。

---

## 🚀 快速开始

### 1. 下载、校验并解压

```bash
VERSION=1.1.5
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
hf download unsloth/Qwen4-35B-A3B-GGUF --include "UD-Q4_K_XL/*" --local-dir models/unsloth-qwen4-35b-a3b-gguf
hf download RadixArk/Qwen4-35B-A3B-Dflash2 --local-dir models/dflash2-radixark
```

主模型为 `UD-Q4_K_XL/` 下的两个 GGUF 分片（25.1 GB + 11.5 GB），草稿约 753 MiB。国内可用 ModelScope 镜像，下载后注意校验哈希。

### 3. 启动服务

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

启动后 OpenAI 兼容接口为 `http://127.0.0.1:18800/v1`（模型名 `qwen4`）。需要局域网访问时改为 `--host 0.0.0.0` 并配置鉴权（见 [server 文档](docs/server.md)）；默认只监听回环地址且无鉴权。1.1.3 默认启用 PM1（`SPLASH_COPY_TRACK=2`）；需要关闭做对照时设置 `SPLASH_COPY_TRACK=0`。要用 Neural Engine 加速 Prefill，在命令前加 `SPLASH_ANE_GDN=1 SPLASH_ANE_GDN_PIPELINE=1`（见上方第 0.3 节）。加载 PEFT 适配器加 `--lora DIR`。约 131K tokens 的输入需要 `--max-context 256K`（128K 上下文的输入上限为 131,071 tokens）；256K / 272K 只作手动实验，日常保持 128K。`--persistent-cache` 让 SSD 前缀缓存在重启后仍然有效；缓存标识变化后的第一个冷请求需要完整 Prefill。其他调优参数实测无收益，不必传，见上方第 0 节。

---

## 🗺️ 版本与发布

Splash-fast 使用独立的语义化版本号（`主.次.修订`），不跟随上游 Splash 的版本号。

- 当前发布：**`1.1.5`**（独立版本号，基于 `1.1.4` / 上游 Splash 1.9.3 + PR #1633，保留 PM1 Copy Drafting、M4 Air 调优与默认关闭的 ANE GDN Prefill；`1.1.4` / `1.1.3` / `1.1.2` / `1.1.1` / `1.0.1` 保留为回退）
  - 归档：`splash-1.1.5-arm64-macos26.tar.gz`（不含模型权重）
  - 发布页：[Releases](https://github.com/flying1574/splash-fast/releases) · [1.1.5](https://github.com/flying1574/splash-fast/releases/tag/1.1.5)
  - 归档由 `Splash-fast release` 工作流（`.github/workflows/m4-air-release.yml`）从带标签的提交构建并发布。
- 完整映射：[VERSIONS.zh-CN.md](VERSIONS.zh-CN.md) · [English](VERSIONS.md) —— 本项目版本 ↔ 上游 Splash 基线 ↔ 包含的 PR/修复 ↔ 实测优化点，以及旧标签 `1.8.2-m4air.1`–`.4` 的沿革。
- 回退：`1.1.2`（`m4air112`）、`1.1.1`（`m4air111`）、`1.0.1`（`m4air101`）、`1.0.0`（`m4air100`）归档独立存放，需手动切换，没有自动降级。

---

## ⚠️ 限制

- **单机数据**：所有数字都来自同一台无风扇 M4 Air 32 GB，纯文本（`--language-only`）。不对其他 Mac、其他模型或视觉能力作声明。
- **质量未完整回归**：当前 Unsloth UD-Q4_K_XL 与 1.1.5 的 Glimmer/Pixtral 路径尚未完成完整质量回归；不能据此宣称它与 QAT 5.2-bit 或官方模型等价。
- **无风扇波动**：跨时段 20–40%，小幅差异需要同轮 ABBA 才能判断。实测仓库里标为估算的数字是估算，不是端到端实测。
- **权重不随仓库分发**：模型和草稿权重及其许可证由各自仓库提供。
- **独立项目**：与 Inco AI 无关，也不是官方 Splash 发布。问题请提到本仓库；上游 Splash 的问题请提到 [incoai/splash](https://github.com/incoai/splash/issues)。

---

## 📚 文档与测评

- 版本映射：[VERSIONS.zh-CN.md](VERSIONS.zh-CN.md) · [English](VERSIONS.md)
- M4 Air 调优笔记：[local-m4-air.md](docs/local-m4-air.md)、[decode 剖析](docs/local-m4-decode-profile.md)、[decode 统计](docs/local-m4-decode-census.md)、[MoE 接受率](docs/local-m4-acceptance-moe.md)
- 发布说明：[1.1.5](docs/release-notes/1.1.5.md)、[1.1.4](docs/release-notes/1.1.4.md)、[1.1.3](docs/release-notes/1.1.3.md)、[1.1.2](docs/release-notes/1.1.2.md)、[1.1.1](docs/release-notes/1.1.1.md)、[1.0.1](docs/release-notes/1.0.1.md)、[1.0.0](docs/release-notes/1.0.0.md)，以及历史快照（[1.8.2-m4air.4](docs/release-notes/1.8.2-m4air.4.md)、[1.8.2-m4air.3](docs/release-notes/1.8.2-m4air.3.md)、[1.8.2-m4air.2](docs/release-notes/1.8.2-m4air.2.md)、[1.8.2-m4air.1](docs/release-notes/1.8.2-m4air.1.md)）
- 完整实测记录与部署指南：[qwen4-35b-a3b-m4-32gb-bench](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench)（[splash-fast 说明](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md) · [方案 A](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/plan-a-qat-splash.md)；文件名沿用旧名，内容已更新为 Unsloth 配置）
- 引擎文档：[docs/README.md](docs/README.md)

---

## Models

Splash-fast 1.1.5 继续使用上游的模型目录；日常方案 A 使用下表第一行的 Unsloth `UD-Q4_K_XL`（见[快速开始](#-快速开始)），QAT 5.2-bit 已不再是默认。上游编排的其他可用模型如下：

| Model | GGUF example | MLX example |
| --- | --- | --- |
| Qwen4-35B-A3B | [`unsloth/Qwen4-35B-A3B-GGUF:UD-Q4_K_XL`](https://huggingface.co/unsloth/Qwen4-35B-A3B-GGUF/tree/main) | [`mlx-community/Qwen4-35B-A3B-4bit`](https://huggingface.co/mlx-community/Qwen4-35B-A3B-4bit/tree/main) |
| Muse-Glimmer-1.5-30B | [`unsloth/Muse-Glimmer-1.5-30B-GGUF:UD-Q4_K_XL`](https://huggingface.co/unsloth/Muse-Glimmer-1.5-30B-GGUF/tree/main) | [`mlx-community/Muse-Glimmer-1.5-30B-MLX-4bit`](https://huggingface.co/mlx-community/Muse-Glimmer-1.5-30B-MLX-4bit/tree/main) |
| Mistral-5-Nano / Pixtral | [`unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF:UD-IQ2_XXS`](https://huggingface.co/unsloth/NemoChonk-Nano-95B-A7B-Preview-GGUF/tree/main) | [`mlx-community/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp`](https://huggingface.co/mlx-community/NemoChonk-Nano-95B-A7B-Preview-oQ4e-mtp/tree/main) |
| Qwen3.8-27B | [`unsloth/Qwen3.8-27B-GGUF:UD-Q4_K_M`](https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/tree/main) | [`mlx-community/Qwen3.8-27B-4bit`](https://huggingface.co/mlx-community/Qwen3.8-27B-4bit/tree/main) |
| Qwen3.6-35B-A3B | [`unsloth/Qwen3.6-35B-A3B-GGUF:UD-Q4_K_M`](https://huggingface.co/unsloth/Qwen3.6-35B-A3B-GGUF/tree/main) | [`mlx-community/Qwen3.6-35B-A3B-4bit`](https://huggingface.co/mlx-community/Qwen3.6-35B-A3B-4bit/tree/main) |
| Qwen3.5-122B-A10B (including Ornith-1.5-122B) | [`unsloth/Ornith-1.5-122B-GGUF:UD-Q4_K_XL`](https://huggingface.co/unsloth/Ornith-1.5-122B-GGUF/tree/main) | [`ornith-ai/Ornith-1.5-122B-MLX-4bit`](https://huggingface.co/ornith-ai/Ornith-1.5-122B-MLX-4bit/tree/main) |
| Qwen3.8-Flash-Next | [`ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF:Q2_0`](https://huggingface.co/ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF/tree/main) | [`mlx-community/Qwen3.8-Flash-Next-4bit`](https://huggingface.co/mlx-community/Qwen3.8-Flash-Next-4bit/tree/main) |
| Flint | [`unsloth/flint-GGUF:UD-Q4_K_XL`](https://huggingface.co/unsloth/flint-GGUF/tree/main) | [`mlx-community/flint-mixed-3-4bit`](https://huggingface.co/mlx-community/flint-mixed-3-4bit/tree/main) |
| Inkling-2-Mini | [`unsloth/Inkling-2-Mini-GGUF:UD-Q4_K_M`](https://huggingface.co/unsloth/Inkling-2-Mini-GGUF/tree/main) | [`mlx-community/Inkling-2-Mini-4bit`](https://huggingface.co/mlx-community/Inkling-2-Mini-4bit/tree/main) |

其他权重格式、LoRA 和本地模型文件用法见 [docs/models.md](docs/models.md)。

## 🙏 引用与参考

- **[YanTianlong-01/sparrow](https://github.com/YanTianlong-01/sparrow)**（Apache-2.0）是面向 16 GB Apple Silicon 的 Splash 1.9.2 优化分支。`1.1.3` 参考并移植了其中的 **PM1 Change-Tracking Copy-Drafting**：
  - 技术要点：在 `LookupIndex` 上增加 CopyTrack 游标，跟踪 64-token 窗口内的局部编辑重对齐，并学习重复替换规则（`old → new`）；由 `SPLASH_COPY_TRACK=0/1/2` 控制，默认 2。
  - 改动位置：`runtime/model/LookupProposals.hpp`、`runtime/model/LookupProposals.cpp`、`runtime/model/Runtime.cpp`（decode 提交时以 `lookup.append(tokens, true)` 启用 CopyTrack）。
  - 参考实现：Sparrow 提交 `cd3529e4c76e7dc6d6cdb191a5f2eafc1716efd0`；Sparrow 的 PM1 受 [0xbyt4/permalloy](https://github.com/0xbyt4/permalloy)（MIT）`src/copy.zig` 启发。
- 本仓库**只采用 PM1**。Sparrow 的其他改动未合入：H1 Thin-KV NVMe Spilling、B3 Prefill↔Decode 内存借用、Cache-Aware MoE Routing（`SPLASH_CACHE_DELTA`）、H2 Persistent Cold Sessions、PM3 Top-K。H2 的等价能力由上游已有的 `--persistent-cache` 提供，本机日常启动脚本已开启。
- Sparrow 的完整修改列表见其 `NOTICE`；许可证归属见 [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES)。

## 📄 来源与许可证

引擎源码源自上游 [Splash](https://github.com/incoai/splash) 1.9.3（Apache-2.0），并包含 [VERSIONS.zh-CN.md](VERSIONS.zh-CN.md) 列出的上游 PR/修复与默认关闭的 M4 测量钩子；`1.1.3` 的 PM1 Copy Drafting 参考并移植自 [Sparrow](https://github.com/YanTianlong-01/sparrow)（Apache-2.0），该 PM1 又受 [permalloy](https://github.com/0xbyt4/permalloy)（MIT）启发，详见“引用与参考”。原始引擎文档保存在 `docs/`。本项目是独立维护的仓库，不代表上游背书。

许可证见 [LICENSE](LICENSE)，第三方声明见 [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES)。模型与草稿权重保留各自许可证。
