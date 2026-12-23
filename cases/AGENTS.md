# `./cases/` — PPTV2L 基准测试与对照验证用例库

本目录存放 `PPTV2L` 各研发阶段的开源基准 Verilog 用例与极简 `Verilog ↔ Lean 4` 对照验证套件。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引与职责边界

| 子目录 | 入口文件 | 作用与收录内容 |
| :--- | :--- | :--- |
| [`./verilog/`](./verilog/) | [`./verilog/AGENTS.md`](./verilog/AGENTS.md) | **Phase 0 开源可综合黄金 Verilog 用例集**：存放 10 个源自 `olofk/serv`、`alexforencich/verilog-axis` 与 `verilog-uart`、配有结构化英文对照注释、单文件独立可综合的 `.v` 模块（60–142 行）。 |
| [`./minimal/`](./minimal/) | [`./minimal/AGENTS.md`](./minimal/AGENTS.md) | **框架可运行性极简对照验证集（Lake 目标 `MinimalCases`）**：包含 5 组专门编写的极简纯组合、同步/异步复位时序及父子模块层次嵌套 `.v ↔ .lean` 配对模块与 `iverilog` 自检测试台 [`./minimal/tb_verify_all.v`](./minimal/tb_verify_all.v)。 |
| [`./lean_ref/`](./lean_ref/) | [`./lean_ref/AGENTS.md`](./lean_ref/AGENTS.md) | **Phase 6 黄金单拍状态机参照集（Lake 目标 `GoldenCases`）**：以显式状态转移描述子 `VModule` 编写的 10 个黄金参照模型、26 条规格证明及与 `iverilog -g2005` 互锁的联合仿真测试套件。 |
| [`./lean/`](./lean/) | [`./lean/AGENTS.md`](./lean/AGENTS.md) | **全框架自顶向下 `Module` 实例化 RTL 验证集（Lake 目标 `ModuleCases`）**：严格按 `Module → Logic (assign / always_star / always_posedge / always_posedge_rst) → Signal (wire / reg) → Basic` 全链路构建全部 10 个开源 RTL 模块及 `UartLoopback` 父子嵌套模块，完成纯端口信号级跨周期黑盒定理证明与同 `GoldenCases` 的无限周期 `∀ t : Nat` 等价证明。 |
| [`./syntax_tests/`](./syntax_tests/) | [`./syntax_tests/AGENTS.md`](./syntax_tests/AGENTS.md) | **极端 Verilog-2005 语法全覆盖压力测试集（Lake 目标 `SyntaxTests`）**：自主编写的 6 组覆盖非 ANSI 端口、宏、大端 `[0:7]`/偏移 `uwire [11:4]`、孤立死逻辑、全算子与无符号传染、`+:`/`-:` 动态读写、`function`/`casez`/`casex`/`repeat`、零数据输入自激信标、二维 `RegMem`、多驱三态 `triBus`、裸 `generate` 与端口符号失配的 `.v ↔ .lean` 模块及逐句对照网页 [`./syntax_tests/compare_viewer.html`](./syntax_tests/compare_viewer.html)。 |
