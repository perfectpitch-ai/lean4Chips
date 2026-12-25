# `./cases/syntax_tests/` — Verilog-2005 极端语法与非可综合/黑箱语法全覆盖压力测试集（五目录并行架构）

本目录统一承载为压测 `Verilog05` 全栈底座（`Prelude` + `SysTasks` + `NonSynth`）语法覆盖率而编写的 9 组高密度测试 `.v` 模块（`st01..st06` 极端可综合语法 + `ns01..ns03` 系统调用/不可综合/黑箱 IP）。旧版 `.lean` 已全部清空，目录已升级为标准的 `rtl` / `lean_ports` / `lean_rtl` / `lean_spec` / `lean_proof` 五目录结构。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 目录内容与子目录索引

| 路径 | 类型 | 作用与当前状态 |
| :--- | :---: | :--- |
| [`./rtl/`](./rtl/) | 子目录（见 [`./rtl/AGENTS.md`](./rtl/AGENTS.md)） | `st01..st06`、`ns01..ns03` 全部 `.v` 源码、数据镜像及 `iverilog -g2005` 自检测试台。 |
| [`./lean_ports/`](./lean_ports/) | 子目录（见 [`./lean_ports/AGENTS.md`](./lean_ports/AGENTS.md)） | 待按新工作流生成 `<Mod>_Ports.lean` 端口契约（当前为空骨架）。 |
| [`./lean_rtl/`](./lean_rtl/) | 子目录（见 [`./lean_rtl/AGENTS.md`](./lean_rtl/AGENTS.md)） | 待按新工作流生成 `<Mod>_Rtl.lean` 纯硬件/伴随模型（旧版已清空）。 |
| [`./lean_spec/`](./lean_spec/) | 子目录（见 [`./lean_spec/AGENTS.md`](./lean_spec/AGENTS.md)） | 待按新工作流生成并填空 `<Mod>_Spec.lean` 规格定义（当前为空骨架）。 |
| [`./lean_proof/`](./lean_proof/) | 子目录（见 [`./lean_proof/AGENTS.md`](./lean_proof/AGENTS.md)） | 待按新工作流生成并闭合 `<Mod>_Proof.lean` 验证定理（当前为空骨架）。 |
| [`./compare_viewer.html`](./compare_viewer.html) | 离线交互网页 | 零外部依赖的本地 `Verilog-2005 ↔ Lean 4` 双栏对照查看器。 |
