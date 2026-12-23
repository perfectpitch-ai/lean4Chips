# `./basic/` — `Verilog05` 核心语义底座（Phase 1–5 全栈：数据 + 信号 + 逻辑 + 模块嵌套 + 参数生成 + 自动证明）

本目录是 Lake 构建目标 **`Verilog05Basic`** 的源码根目录（`srcDir = "basic"`），完整承载 [`../plans.md`](../plans.md) 中 **Phase 1（四态数据与运算基座）→ Phase 2（原名信号流类型）→ Phase 3（组合逻辑与时序逻辑映射）→ Phase 4（模块抽象与层次化嵌套）→ Phase 5（参数与生成块扩展）** 以及高可读语法糖与专用证明自动化的 Lean 4 实现。同一源语言标准的代码按版本聚合在专属命名空间与子目录下（当前为 **`Verilog05`**，对应 `IEEE Std 1364-2005`）。

上级入口：[`../AGENTS.md`](../AGENTS.md) | 框架技术手册：[`../.knowledge/framework/AGENTS.md`](../.knowledge/framework/AGENTS.md)

---

## 目录内容与子目录索引

| 路径 | 类型 | 内容说明 |
| :--- | :---: | :--- |
| [`./plans.md`](./plans.md) | 设计规划 | Phase 1 底层四态双平面编码设计蓝图及向信号层/逻辑层衔接的架构说明。 |
| [`./Verilog05/`](./Verilog05/) | 子目录（见 [`./Verilog05/AGENTS.md`](./Verilog05/AGENTS.md)） | **`Verilog05` 命名空间语义底座源码**：对外提供一站式 `import Verilog05.Prelude` + `open Verilog05` 接口，完整保留 `wire`、`uwire`、`tri`、`reg`、`integer`、`genvar`、`parameter`、`localparam` 等原名，覆盖组合/时序逻辑、层次化 `VModule` / `MooreModule` / `portConn`、`UnpackedArray`、高可读 Verilog 记号（`c ?ᵥ t : f`、`x⟦hi : lo⟧`、`x⟦base +: w⟧`、`==ᵥ` 等）及一键自动证明策略 `v05_decide`。 |
