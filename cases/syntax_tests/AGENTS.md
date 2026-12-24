# `./cases/syntax_tests/` — Verilog-2005 极端语法与非可综合/黑箱语法全覆盖压力测试集

本目录统一承载专门为压测 `Verilog05` 全栈底座（`Prelude` + `SysTasks` + `NonSynth`）语法覆盖率而自主编写的 **9 组高密度语法测试与非可综合/黑箱对照模块**，遵循全工程统一标准，仅设 `rtl/`、`lean_rtl/`、`lean_spec/` 三个子目录。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 目录内容与子目录索引

| 路径 | 类型 | 作用与收录内容 |
| :--- | :---: | :--- |
| [`./rtl/`](./rtl/) | 子目录（见 [`./rtl/AGENTS.md`](./rtl/AGENTS.md)） | 6 个可综合极端语法模块（`st01`–`st06`）、3 组非可综合/调试/黑箱模块及配套存储镜像（`ns01`–`ns03`），以及 `iverilog -g2005` 自检测试台（`tb_syntax_tests.v`、`tb_ns01_ns02.v`、`ns03_tb_force_and_task.v`）。 |
| [`./lean_rtl/`](./lean_rtl/) | 子目录（见 [`./lean_rtl/AGENTS.md`](./lean_rtl/AGENTS.md)） | Lake 库 `SyntaxTests` 源码根，直接平铺存放全部 `St01`–`St06` 与 `Ns01`–`Ns03` 共 10 个 `.lean` 模块及零 `sorry` 语法验证定理。 |
| [`./lean_spec/`](./lean_spec/) | 子目录（见 [`./lean_spec/AGENTS.md`](./lean_spec/AGENTS.md)） | 与 `minimal/`、`real/` 保持一致的 `Lean-SPEC` 规格目录骨架。 |
| [`./compare_viewer.html`](./compare_viewer.html) | 离线交互网页 | 零外部依赖的本地 `Verilog-2005 ↔ Lean 4` 双栏联动 & 逐句卡片对照查看器。 |
