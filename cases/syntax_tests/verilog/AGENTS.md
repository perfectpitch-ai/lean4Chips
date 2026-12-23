# `./cases/syntax_tests/verilog/` — 极端语法覆盖 Verilog-2005 源码与仿真台

本子目录存放 6 个专门用于覆盖 `IEEE Std 1364-2005` 各类语法特性与语义陷阱的自包含 `.v` 模块及 `iverilog -g2005` 仿真自检测试台。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单与覆盖语法矩阵

| 文件 | 端口特征 | 集中覆盖的 Verilog-2005 语法特性 |
| :--- | :--- | :--- |
| [`./st01_lexical_decl_and_ranges.v`](./st01_lexical_decl_and_ranges.v) | 非 ANSI 传统端口列表（2 入 5 出） | `` `begin_keywords "1364-2005" ``、`` `default_nettype none ``、无参/带参 `` `define ``、`` `ifdef/`else/`endif ``、多进制与有符号字面量（含 `_`）、**大端升序 `[0:7]`**、**非零偏移 `uwire [11:4]`**、属性 `(* ... *)`、**完全孤立的死代码线网**与零输入依赖常量输出。 |
| [`./st02_expr_signed_ctx_and_slices.v`](./st02_expr_signed_ctx_and_slices.v) | 混合 `signed`/`unsigned` 多端口（5 入 15 出） | 全 6 种一元归约（`&, ~&, \|, ~\|, ^, ~^`）、按位同或 `~^`、逻辑与四态全等（`===, !==`）、**无符号传染陷阱**（`s_a < u_b` vs `$signed`）、`>>>` vs `>>`、左值拼接 5-bit 上下文加法、有符号 `/` 与 `%`、多比特嵌套重复 `{2{...}}`、动态 `+:` / `-:` 读写。 |
| [`./st03_proc_cases_loops_and_funcs.v`](./st03_proc_cases_loops_and_funcs.v) | 组合控制与有符号输入（5 入 6 出） | `localparam` 常量 `function`、传统 `function`、ANSI `function automatic`、显式敏感列表、命名块局部变量、阻塞赋值顺序覆盖链（SSA）、前置默认防 Latch 非完备 `case`、重叠 `casez`、`casex`、递减步进 `for` 与 `repeat (3)`。 |
| [`./st04_seq_clocks_resets_and_beacon.v`](./st04_seq_clocks_resets_and_beacon.v) | **零外部数据输入**（仅时钟/复位/保持控制） | 声明初值自激 4-bit LFSR 信标、**与端口完全无关的孤立自增时序寄存器**、同步复位、`always @(posedge clk or posedge arst)`、`always @(posedge clk or negedge arst_n)` + 左值拼接 `<=`、`always @(negedge clk)`。 |
| [`./st05_mem2d_and_tribus.v`](./st05_mem2d_and_tribus.v) | 双读单写 RAM + 双三态驱动（10 入 4 出） | 解包二维寄存器堆 `reg [7:0] rf_mem [0:3]`、`for` 循环同步复位初始化与写使能更新、异步双端口索引读、**多驱动三态总线 `tri [7:0]`**（`'bz` 悬浮与双源竞争冲突产 `'bx`）。 |
| [`./st06_generate_and_port_adapt_top.v`](./st06_generate_and_port_adapt_top.v) | 单文件父子双模块层次化（3 入 6 出） | `$clog2`、`2 ** EXP`、省略外层 `generate` 关键字的**裸 `for`/`if`/`case` 生成块**、`defparam`、悬空输出端口 `.unused_parity()`，以及 **IEEE 1364 Sec 12.3.3 跨模块端口位宽与符号失配扩展/截断**。 |
| [`./tb_syntax_tests.v`](./tb_syntax_tests.v) | 顶层仿真自检测试台 | 在 `iverilog -g2005 -Wall` 下对 `st01`–`st06` 全部边界行为执行自动断言校验（`err_cnt=0`）。 |
