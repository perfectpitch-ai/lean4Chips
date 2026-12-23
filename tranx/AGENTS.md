# `tranx/` — PPTV2L 自动化翻译器引擎（Verilog / SystemVerilog → Lean 4）

本目录是 `PPTV2L` **自动化翻译器本体（Translator Engine）** 的规划与工程实现主目录，负责将通过语法/综合检查的 Verilog-2005（`.v`）及后续 SystemVerilog（`.sv`）可流片 RTL 代码，自动、保结构、高可读且语义忠实地翻译为基于 [`../basic/Verilog05/`](../basic/Verilog05/) 底座的 Lean 4 形式化模型与配套验证骨架。

上级入口：[`../AGENTS.md`](../AGENTS.md) | 总体阶段规划：[`../plans.md`](../plans.md) | 语义与框架知识核：[`../.knowledge/AGENTS.md`](../.knowledge/AGENTS.md)

---

## 1. 当前目录文件清单

| 文件 | 作用说明 |
| :--- | :--- |
| [`./AGENTS.md`](./AGENTS.md) | 本目录的智能体导航入口与模块职责契约。 |
| [`./plans.md`](./plans.md) | **翻译器本体调研报告、架构选型依据与分阶段实施计划**：包含对平级参考仓库 `/home/shuchang/sparkle`（`Verilean/sparkle`）的源码级评估，对 `Rtl2lean`、`VerilLean`、HOL4 Verilog、`slang`/`pyslang`、LLVM `CIRCT`（`moore` 方言）与 `Yosys` 的横向对比，以及 `slang/pyslang → V2L-HIR → Verilog05 Lean Emitter + CoSim/Theorem Harness` 的完整路线图。 |

---

## 2. 维护与演进准则

1. 在启动 `tranx/` 下任何具体子模块（如前端解析桥接器、高阶结构化 IR、SSA/过程块规约器、Lean 4 代码生成器、差分仿真测试框架）编码时，必须严格遵守 [`../AGENTS.md`](../AGENTS.md) 的链式治理规则：为每个新建子目录同步创建对应的 `AGENTS.md`，并在本文件中更新子目录索引。
2. 翻译器生成的目标代码必须严格对齐 [`../basic/Verilog05/Prelude.lean`](../basic/Verilog05/Prelude.lean) 的公共接口及 [`../.knowledge/framework/02-readable-translation-idioms.md`](../.knowledge/framework/02-readable-translation-idioms.md) 中总结的语法规范与 6 大 RTL 语义避坑准则，并以 [`../cases/lean_ref/GoldenCases/`](../cases/lean_ref/GoldenCases/) 中的 10 个黄金手工核验模型作为输出质量与可读性标杆。
