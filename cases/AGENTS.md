# `./cases/` — PPTV2L 基准测试、语法压测与形式化验证用例总库

本目录存放 `PPTV2L` 各研发阶段的 Verilog-2005 基准模块、`Lean-RTL` 硬件模型与 `Lean-SPEC` 形式化规格验证套件，划分为 **`minimal`**、**`real`** 与 **`syntax_tests`** 三大一级子目录。

**统一目录结构规范**：每个一级子目录下**仅包含三个标准子目录**：
- `rtl/`：原始 Verilog-2005（`.v`）源码及配套 `iverilog` 测试台；
- `lean_rtl/`：直接存放扁平化的 `Lean-RTL` 硬件定义文件（`.lean`，无多余嵌套包目录）；
- `lean_spec/`：直接存放对应的 `Lean-SPEC` 规格定义、辅助子定理与最终正确性证明定理文件（`.lean`）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引与职责边界

| 子目录 | 入口文件 | 作用与收录内容 |
| :--- | :--- | :--- |
| [`./minimal/`](./minimal/) | [`./minimal/AGENTS.md`](./minimal/AGENTS.md) | **极简原理验证与 `Lean-RTL / Lean-SPEC` 范式打样集（Lake 目标 `MinimalCases` + `MinimalSpec`）**：下辖 `rtl/`、`lean_rtl/` 与 `lean_spec/`，包含 6 组覆盖纯组合、同步/异步复位时序、父子模块嵌套及**参数化 `N` 维向量逐元素最大值合并（`min_vec_max_merge`，演示纯 `def` `Lean-RTL` + 前置辅助小定理 + `Lean-SPEC` `def` + 紧接总 `theorem` 范式）**的极简用例。 |
| [`./real/`](./real/) | [`./real/AGENTS.md`](./real/AGENTS.md) | **真实开源流片级 RTL 用例集（Lake 目标 `ModuleCases`）**：下辖 `rtl/`（10 个源自 `serv`、`verilog-axis`、`verilog-uart` 的独立可综合 `.v`）、`lean_rtl/`（直接平铺自顶向下 `Module → Logic → Signal → Basic` 实现的 10 个模块 + `UartLoopback`）与 `lean_spec/`（顶层形式化规格目录）。 |
| [`./syntax_tests/`](./syntax_tests/) | [`./syntax_tests/AGENTS.md`](./syntax_tests/AGENTS.md) | **全语法覆盖压力测试集（可综合极端语法 `st01..st06` + 系统调用/不可综合/黑箱 IP `ns01..ns03`，Lake 目标 `SyntaxTests`）**：下辖 `rtl/`、`lean_rtl/`、`lean_spec/` 及离线双栏对照网页 [`./syntax_tests/compare_viewer.html`](./syntax_tests/compare_viewer.html)。 |
