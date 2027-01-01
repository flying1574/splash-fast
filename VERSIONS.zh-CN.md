# 版本映射表

Splash-fast 使用**自己的**发布版本号（`主.次.修订`，无 `v` 前缀），不跟随上游 Splash 的版本号。本表记录每个 Splash-fast 版本对应的上游 Splash 基线和提交、包含的上游 PR/修复，以及在同一台无风扇 MacBook Air M4 32GB 上的实测效果。

**English**: [VERSIONS.md](VERSIONS.md)

规则：

- 引擎行为只通过上游 Splash 提交/PR，或下表列出的项目专属改动/参考实现来改变；`1.1.4` 合并上游 1.9.3 并保留 `1.1.3` 从 Sparrow 移植的 PM1 Copy Drafting；`1.1.5` 在 `1.1.4` 上加入上游 PR #1633，见下表与“各改动详情”。
- 本项目不代表上游背书；上游 Splash（`incoai/splash`）仍是正式项目。
- 本项目发布使用独立版本号（`主.次.修订`），并在这里映射到上游基线；`-rc.N` 仅作预发布构建快照。`1.9.1-m4air.1-rc1/rc2` 是上游 1.9.1 候选构建标签（正式发布为 **`1.0.1`**）；`1.1.0-rc.1` 是 **`1.1.1`** 的候选：本仓库里的 `1.1.0` tag 是上游 Splash 自己的 1.1.0（2026-09），所以正式版跳过这个号；`1.1.2-rc.1` 是 **`1.1.2`** 的候选；`1.1.4-rc.pr1633` 是 **`1.1.5`** 的候选。
- `1.1.1` 之前的数据用 Qwen4-35B-A3B QAT 5.2-bit MLX 测得；`1.1.1`–`1.1.3` 用 Unsloth UD-Q4_K_M GGUF，`1.1.4` 起方案 A 改用 Unsloth Dynamic v3.5 UD-Q4_K_XL GGUF。
- M4 Air 数据均来自同一台无风扇 MacBook Air M4 32GB，配置为 RadixArk DFlash2 + `nvfp4` KV + 128K 上下文 + 24 GiB 预算；完整方法和原始数据见 [实测仓库](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench)。

## 本仓库的发布版本

| Splash-fast | 日期 | 上游 Splash 基线 | 包含的上游改动 | M4 Air 上测到的优化 |
|---|---|---|---|---|
| `1.1.5` | 2027-01-01 | Splash **1.9.3** + [PR #1633](https://github.com/incoai/splash/pull/1633)（`303d981d`） | **Streamed MoE Chained Execution**：对 `MOE_TILES_ALL` / `MOE_TILES_RESIDENT` / `MOE_TILES_LOADED` 全部启用 Chained MoE；链式 kernel 按选中范围取专家；其余继承 `1.1.4`（PM1 Copy Drafting、M4 调优、默认关闭的 ANE GDN Prefill、Glimmer/Pixtral） | CI `1.1.4-rc.pr1633` 构建/测试全部通过；本机 ABBA（8K/32K/64K 各 1 轮冷热）：冷 Decode **42.20→50.50 / 43.40→47.10 / 47.50→50.30 tok/s（+19.7% / +8.5% / +5.9%）**；热 Decode 8K +6.4%、64K +24.1%、32K −14.4%（接受率波动）；冷 TTFT −1.9/−3.8/−4.4%（热漂移内，未定）；`--verify-rows all` 输出与 1.1.4 逐字一致；原始数据见 bench `results/plan-a-fast114-vs-pr1633-abba.tsv` |
| `1.1.4` | 2027-01-01 | Splash **1.9.3**（`0f6074d4`，2026-12-28） | 完整合并上游 1.9.3 的 21 个提交：Qwen GDN 归一化/decay 的 FP32 对齐、专家预取与流式专家保留、ANE FFN 启动修复、Qwen Q8_0 vision projector、严格 JSON Schema/工具调用修复；整合 Muse Glimmer 1.5 与 Mistral 5 Nano / Pixtral 视觉支持；SSD 缓存加密与 API/CLI 更新。保留 PM1 Copy Drafting、M4 Air 调优与默认关闭的 ANE GDN Prefill | CI `1.1.4-rc.1` 构建/测试全部通过；本机 M4 Air 单轮验证：Qwen4 8K/32K 冷 TTFT **19.61 / 84.20 s**、冷 Decode **42.1 / 43.7 tok/s**，ANE P3 8K 冷 TTFT **16.51 s**（`ane_gdn` pipelined 2 条命令、120 次评估、0 重算）；Glimmer/Pixtral 代码已整合但未下载权重烟测。持久缓存重建一次，greedy 输出可能因 GDN 数值对齐而变化；`1.1.3` 保留回退 |
| `1.1.3` | 2026-12-27 | Splash **1.9.2**（`9b9c018a`，同 `1.1.2`） | 无新增上游改动；项目专属：从 [Sparrow](https://github.com/YanTianlong-01/sparrow)（`cd3529e4`）移植 **PM1 Change-Tracking Copy-Drafting**（`SPLASH_COPY_TRACK=0/1/2`，默认 2；`LookupProposals` + `Runtime.cpp`） | 高复制编码任务（纯重命名，2980 字符）6 遍 ABBA：Decode `SPLASH_COPY_TRACK=0` 均值 **91.37** → `2` **107.80 tok/s（+18.0%，中位数 +14.7%）**，接受率 **77.3% → 85.7%**，6/6 最终输出一致；较早 4 遍同类任务 +20.7%、4/4 一致；通用 8K 单轮无回退（56.6→56.9 / 60.5→61.5 tok/s）。不改变缓存/KV/权重格式 |
| `1.1.2` | 2026-12-27 | Splash **1.9.2**（`9b9c018a`） | 上游 1.9.2 合并进 `1.1.1` 引擎（保留默认关闭的 ANE GDN Prefill；ANE split 适配 1.9.2 单遍 prefill 命令） | **同热态 ABBA 与 `1.1.1` 无稳定差异**（8K/32K 冷 TTFT 对称均值 20.93 vs 21.66 / 91.95 vs 90.45 s；差异在热漂移/接受率波动内）：本机 BF16 Prefill 下上游 1.9.2 **没有可测的单请求提速**。单臂三轮（8K/32K 在 `nominal` 热态）：8K/32K/64K/128K 冷 TTFT 18.15 / 76.48 / 159.70 / 358.37 s、冷 Decode 55.2 / 48.7 / 49.8 / 44.7 tok/s、冷接受率 0.574 / 0.473 / 0.577 / 0.533。ANE P3 8K 冷 TTFT 17.68 → 14.51 s（命令全部流水线、0 次重算）。上游 1.9.2 首次会清空持久缓存；`--activations auto` 在本机仍为 BF16 Prefill。原始数据见[实测仓库第 3.11 节](https://github.com/flying1574/qwen4-35b-a3b-m4-32gb-bench/blob/main/docs/zh-CN/splash-fast-m4-air.md) |
| `1.1.1` | 2026-12-24 | Splash **1.9.1**（`4250b866`） | 引擎与 `1.0.1` 相同，加入 Splash-fast 的 ANE GDN Prefill（默认关闭；`SPLASH_ANE_GDN=1`、`SPLASH_ANE_GDN_PIPELINE=1`） | ANE 关：`--verify-rows all` 下输出与 `1.0.1` 逐位相同，内存规划相同，速度差异在热漂移内。ANE 开（Unsloth UD-Q4_K_M）：8K/32K 冷 TTFT P3 **−12.2% / −20.1%**，Decode 不变；常驻 KV 159,744 → 114,688 tokens |
| `1.0.1` | 2026-12-22 | Splash **1.9.1**（`4250b866`） | 上游 1.9.1 原样；仅保留默认关闭的 M4 测量钩子（PR #1308 已移除） | 方案 A 相对 `1.0.0`：8K/32K/64K/128K 冷 TTFT 约 **−12.9% / −10.2% / −8.9% / −7.2%**；相对官方 1.9.1 的 128K 三轮同热态：冷 TTFT 400.38 vs 410.69 s、冷 Decode 35.3 vs 36.3 tok/s、接受率 0.369 vs 0.363，无独立增益。缓存格式 v3，旧 v2 缓存需重建 |
| `1.0.0` | 2026-12-21 | Splash **1.8.2**（`dc47951c`） | [PR #1233](https://github.com/incoai/splash/pull/1233)；[PR #1307](https://github.com/incoai/splash/pull/1307)、[#1245](https://github.com/incoai/splash/pull/1245)、[#1246](https://github.com/incoai/splash/pull/1246)、[#1200](https://github.com/incoai/splash/pull/1200)、[#1257](https://github.com/incoai/splash/pull/1257)、[#1224](https://github.com/incoai/splash/pull/1224)、[#1269](https://github.com/incoai/splash/pull/1269)、[#1215](https://github.com/incoai/splash/pull/1215) 子集；`ExpertStore` 64 槽暂存上限（`ceb56d0e`）、[PR #1308](https://github.com/incoai/splash/pull/1308)、内联 `BufferList`（`c9ada268`）；[PR #1333](https://github.com/incoai/splash/pull/1333) QSA 切片 | 相对官方 Splash 1.8.2 的累计收益：#1233 让冷 TTFT −5.2%（32K）/−5.9%（64K）；PR 集合再让冷 TTFT −5.6%（8K）/−4.6%（32K）/−2.2%（64K），Decode 验证周期均值 −4.18%；Decode 集合让验证周期 −3.01%（同热态 −7.26%），专家 SSD 读次 −33.9%；#1333 让 QSA block-indexer 内核 −21% 至 −24%，折算冷 TTFT −0.4% 至 −1.1%。这是首个独立版本，引擎代码与旧 fork 快照 `1.8.2-m4air.4` 相同。 |

上游 1.9.0 实验没有发布对应版本；见下面旧版本沿革。

## 旧版本沿革（独立版本号之前）

以下标签来自旧仓库，是 1.0.0 之前的版本快照。除注明外，上游基线均为 Splash 1.8.2（`dc47951c`）。列出这里是为了保留历史与实测数据。

| 旧标签 | 新增的上游改动 | M4 Air 上的单步实测 |
|---|---|---|
| `1.8.2-m4air.1` | [PR #1233](https://github.com/incoai/splash/pull/1233)：Qwen4 QSA 稀疏 Prefill 的 per-part block list | 相对官方 1.8.2 冷 TTFT：32K **−5.2%**，64K **−5.9%** |
| `1.8.2-m4air.2` | [#1307](https://github.com/incoai/splash/pull/1307)、[#1245](https://github.com/incoai/splash/pull/1245)、[#1246](https://github.com/incoai/splash/pull/1246)、[#1200](https://github.com/incoai/splash/pull/1200)、[#1257](https://github.com/incoai/splash/pull/1257)、[#1224](https://github.com/incoai/splash/pull/1224)、[#1269](https://github.com/incoai/splash/pull/1269)、[#1215](https://github.com/incoai/splash/pull/1215) 子集 | 冷 TTFT：8K **−5.6%**、32K **−4.6%**、64K **−2.2%**；Decode 验证周期均值 **−4.18%** |
| `1.8.2-m4air.3` | `ExpertStore` 64 槽暂存上限（`ceb56d0e`）、[PR #1308](https://github.com/incoai/splash/pull/1308)、内联 `BufferList`（`c9ada268`） | 验证周期 **−3.01%**（12 组均值），同热态稳态轮 **−7.26%**；专家 SSD 读次 **−33.9%**；端到端 Decode **+3.23%** |
| `1.8.2-m4air.4` → **`1.0.0`** | [PR #1333](https://github.com/incoai/splash/pull/1333) QSA 切片：64 行 block-indexer 评分、12-bit 两遍 Top-K、PLE Scratch 复用 | QSA block-indexer 内核 **−21% 至 −24%**；注意力层合计 **−3.9% 至 −13.1%**；输出摘要逐位一致；折算冷 TTFT **−0.4% 至 −1.1%** |
| `1.9.0-m4air.1-rc1`（未采用） | 上游 Splash **1.9.0** + [PR #1308](https://github.com/incoai/splash/pull/1308) + M4 测量钩子 | 同热态验证周期 90.2 / 90.0 / 90.5 ms（Splash-fast 1.8.2 / 官方 1.9.0 / Splash-fast 1.9.0）；没有可测收益，且上游 1.9.0 会改变持久缓存格式、常驻专家从 9,421 降到 9,234。不包含在 `1.0.0` 中。 |
| `1.9.1-m4air.1-rc1`（未采用） | 上游 Splash **1.9.1** + [PR #1308](https://github.com/incoai/splash/pull/1308) + M4 测量钩子 | 方案 A 的 8K/32K/64K/128K 对比官方 1.9.1 没有可测 Prefill 增益，冷 Decode/接受率偏低（128K 接受率 0.357 vs 0.456）；移除 #1308 后发布 rc2 |
| `1.9.1-m4air.1-rc2` → **`1.0.1`** | 上游 Splash **1.9.1** + M4 测量钩子 | 128K 三轮同热态与官方 1.9.1 基本等价（冷 TTFT 400.38 vs 410.69 s、冷接受率 0.369 vs 0.363）；移除 #1308 后转正，定档独立版本 `1.0.1` |

## 各改动详情

- **PM1 Copy Drafting（`1.1.3`，来自 Sparrow）** — 参考 [YanTianlong-01/sparrow](https://github.com/YanTianlong-01/sparrow)（Apache-2.0）的 PM1：在 `LookupIndex` 上增加 CopyTrack，跨 64-token 窗口桥接局部编辑并学习重复替换（`old → new`）；`SPLASH_COPY_TRACK=0` 原版 lookup、`1` 仅编辑桥接、`2` 编辑桥接+替换学习（默认 2）。移植位置：`runtime/model/LookupProposals.hpp`、`runtime/model/LookupProposals.cpp`、`runtime/model/Runtime.cpp`。Sparrow 的 PM1 受 [0xbyt4/permalloy](https://github.com/0xbyt4/permalloy)（MIT，`src/copy.zig`）启发。仅采用 PM1：H1 Thin-KV、B3 Prefill↔Decode 内存借用、Cache-Aware MoE Routing（`SPLASH_CACHE_DELTA`）、H2 Persistent Cold Sessions、PM3 Top-K 均未合入。
- **PR #1233** — Qwen4 QSA 稀疏 Prefill 的 per-part block list；输出变化仅限 BF16 舍入顺序。
- **内核 / Decode PR 集** — #1307（稀疏注意力 block 基址指针、NVFP4 展开、GQA 步进）、#1245（单 split 注意力 reduce 快路径）、#1246（GDN prefill scan 每 lane 两状态行）、#1200（greedy argmax `float4` 向量化）、#1257（Prefill PLE `pread` 移出主循环）、#1224（Prefill 阶段复用 target 临时显存给 draft context）、#1269（SSD reader 8 块批量领取）、#1215 子集（打包 token 索引 `uint32`、并行重建索引、减少扫描）。
- **Decode 集** — `ExpertStore` 暂存上限 256 → 64 槽并加 `retireAhead()`（释放约 495 MiB 给常驻路由专家，9,153 → 9,417 / 10,240）；PR #1308 为 DFlash2 草稿 LM head 等小 M 投影实例化融合 `_f32` GGUF Decode 内核；`c9ada268` 内联绑定 `BufferList`，去掉每层 dispatch 的堆分配。
- **PR #1333 QSA 切片** — `BLOCK_INDEXER_PREFILL_ROWS = 64`（每个暂存 block index 服务 64 个 query）、Prefill 与 verify-tree 的多步 `scoreGroups`、12-bit 两遍 Radix Top-K（每行只读 2 遍评分，block ID 全程 `uint32`，支持 256K / 65,536 blocks）、流式 PLE Scratch 复用（`carried = false`），以及 M4 10 核 staged K-split 保护。未包含 #1333 的 Fine-Row（17–192 行）和 64-lane 并发部分：单请求 DFlash2 验证行数更少，不走这些路径。

## 上游同步策略

- 每一行都记录上游 Splash 版本和提交。上游出新版本时，先在这台 M4 Air 上按实测仓库同样的 A/B 规则对比，再决定是否进入新的 Splash-fast 版本。
- 上游 `1.9.0` 已测但 `1.0.0` **不采用**：单请求没有可测收益，持久缓存格式要重建，常驻专家还会减少。
- 本仓库中没有对应上游 PR 链接的改动都是项目专属修复，发布前必须登记在本表里。
