# `./cases/` — PPTV2L 基准测试与对照验证用例库

本目录存放 `PPTV2L` 各研发阶段的开源基准 Verilog 用例与极简 `Verilog ↔ Lean 4` 对照验证套件。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引与职责边界

| 子目录 | 入口文件 | 作用与收录内容 |
| :--- | :--- | :--- |
| [`./verilog/`](./verilog/) | [`./verilog/AGENTS.md`](./verilog/AGENTS.md) | **Phase 0 开源可综合黄金 Verilog 用例集**：存放 10 个源自 `olofk/serv`、`alexforencich/verilog-axis` 与 `verilog-uart`、配有结构化英文对照注释、单文件独立可综合的 `.v` 模块（60–142 行）。 |
| [`./minimal/`](./minimal/) | [`./minimal/AGENTS.md`](./minimal/AGENTS.md) | **框架可运行性极简对照验证集（Lake 目标 `MinimalCases`）**：包含 5 组专门编写的极简纯组合、同步/异步复位时序及父子模块层次嵌套 `.v ↔ .lean` 配对模块与 `iverilog` 自检测试台 [`./minimal/tb_verify_all.v`](./minimal/tb_verify_all.v)。 |
| [`./lean_ref/`](./lean_ref/) | [`./lean_ref/AGENTS.md`](./lean_ref/AGENTS.md) | **Phase 6 开源黄金用例高可读 Lean 4 参考集与形式化验证库（Lake 目标 `GoldenCases`）**：存放对 [`./verilog/`](./verilog/AGENTS.md) 全部 **10 个开源黄金模块**的高可读 Lean 4 对译、26 条零 `sorry` 功能规格等价证明定理，以及与 `iverilog -g2005` 零误差互锁的联合仿真测试套件（[`./lean_ref/tb_golden_cosim.v`](./lean_ref/tb_golden_cosim.v) ↔ [`./lean_ref/GoldenCases/CoSimCheck.lean`](./lean_ref/GoldenCases/CoSimCheck.lean)）。 |
