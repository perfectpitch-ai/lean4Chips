# `./cases/syntax_tests/` — Verilog-2005 极端语法覆盖压力测试与逐句对照集

本目录存放专门为压测 `Verilog05` Lean 4 语义底座语法覆盖率而自主编写的 **6 组高密度语法测试 RTL 模块**（端口规模从零数据输入自激信标到 15 端口异构混合符号接口不等，包含与端口无关的孤立内部逻辑、宏、非标准位序、全运算符、`case/casez/casex`、二维 RAM、多驱动三态 `tri` 总线、裸 `generate` 与跨模块位宽/符号失配连接）、`iverilog -g2005` 仿真测试台、全栈 `Module` Lean 4 形式化证明及双栏逐句对照网页。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 目录内容与子目录索引

| 路径 | 类型 | 作用与收录内容 |
| :--- | :---: | :--- |
| [`./verilog/`](./verilog/) | 子目录（见 [`./verilog/AGENTS.md`](./verilog/AGENTS.md)） | 6 个带有 `[S1]..[S11]` 逐句锚点的 Verilog-2005 压力测试源码（`st01`–`st06`）与 `iverilog -g2005` 自检测试台 [`./verilog/tb_syntax_tests.v`](./verilog/tb_syntax_tests.v)。 |
| [`./lean/`](./lean/) | 子目录（见 [`./lean/AGENTS.md`](./lean/AGENTS.md)） | Lake 库 `SyntaxTests` 源码根，按 `Module → Logic → Signal → Basic` 全链路 1:1 对译并证明全部 6 个语法测试模块（零 `sorry`）。 |
| [`./compare_viewer.html`](./compare_viewer.html) | 离线交互网页 | 零外部依赖的本地 `Verilog-2005 ↔ Lean 4` 双栏联动 & 逐句卡片对照查看器（点击任一 `[Si]` 语句块即可高亮对应代码、行号范围与 IEEE 1364-2005 映射说明）。 |
