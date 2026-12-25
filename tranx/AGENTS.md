# `tranx/` — PPTV2L 自动化翻译器引擎（Verilog / SystemVerilog → Lean 4）

本目录是 `PPTV2L` **自动化翻译器本体（Translator Engine）** 的规划与工程实现主目录，负责将芯片级工程中的 Verilog-2005（`.v`）及后续 SystemVerilog（`.sv`）代码——**涵盖纯可综合 RTL、内嵌调试与断言代码、不可综合仿真/Testbench 代码，以及黑箱 IP 模块（仅提供行为级仿真版本或完全无源码空壳）**——按四模式分级架构自动、保结构、高可读且语义忠实地翻译为基于 [`../basic/Verilog05/`](../basic/Verilog05/) 底座（及 `Debug` / `Sim` / `BlackBox` 扩展层）的 Lean 4 形式化模型、Assume-Guarantee 黑箱契约与配套验证骨架。

上级入口：[`../AGENTS.md`](../AGENTS.md) | 总体阶段规划：[`../plans.md`](../plans.md) | 语义与框架知识核：[`../.knowledge/AGENTS.md`](../.knowledge/AGENTS.md)

---

## 1. 当前目录文件清单

| 文件 | 作用说明 |
| :--- | :--- |
| [`./AGENTS.md`](./AGENTS.md) | 本目录的智能体导航入口与模块职责契约。 |
| [`./plans.md`](./plans.md) | **翻译器本体调研报告、四模式架构选型依据与八阶段（Phase T0–T7）实施计划**：包含对平级参考仓库 `/home/shuchang/sparkle`（`Verilean/sparkle`）的源码级评估，对 `Rtl2lean`、`VerilLean`、HOL4 Verilog、`slang`/`pyslang`、LLVM `CIRCT`（`moore` 方言）与 `Yosys` 的横向对比，以及支持 `strict-rtl`（纯可综合）、`rtl-debug`（日志与 `$stop` 断言提取）、`sim-behavioral`（`#delay`/`initial`/`$readmemh`/Testbench 降级）和 `blackbox-ip`（无源码契约公理轨 + 仅仿真版降级抽象轨）的完整编译器路线图。 |

---

## 2. 维护与演进准则

1. 在启动 `tranx/` 下任何具体子模块（如前端解析桥接器、高阶结构化 IR、SSA/过程块规约器、Lean 4 代码生成器、差分仿真测试框架）编码时，必须严格遵守 [`../AGENTS.md`](../AGENTS.md) 的链式治理规则：为每个新建子目录同步创建对应的 `AGENTS.md`，并在本文件中更新子目录索引。
2. 翻译器生成的目标代码必须严格对齐 [`../basic/Verilog05/Prelude.lean`](../basic/Verilog05/Prelude.lean) 的公共接口、[`../.knowledge/framework/02-readable-translation-idioms.md`](../.knowledge/framework/02-readable-translation-idioms.md) 中的 6 大 RTL 语义避坑准则以及 [`../.knowledge/framework/06-four-stage-parallel-workflow.md`](../.knowledge/framework/06-four-stage-parallel-workflow.md) 规定的**四文件并行标准**（自动生成 `<Mod>_Ports.lean`、`<Mod>_Rtl.lean`、`<Mod>_Spec.lean` Virtual Frame 签名壳以及 `<Mod>_Proof.lean` 锁定定理签名外壳），以 [`../cases/minimal/`](../cases/minimal/AGENTS.md) 中的 `MinVecMaxMerge_*` 四件套作为标准输出样板。
