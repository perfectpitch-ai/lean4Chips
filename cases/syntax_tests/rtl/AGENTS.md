# `./cases/syntax_tests/rtl/` — 极端可综合语法与非可综合/黑箱 Verilog-2005 源码及仿真台

本子目录存放覆盖 `IEEE Std 1364-2005` 可综合极端特性（`st01`–`st06`）及系统调用/不可综合仿真/黑箱 IP 特性（`ns01`–`ns03`）的自包含 `.v` 源码、数据镜像文件与 `iverilog -g2005` 仿真自检台。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单与覆盖语法矩阵

| 文件 | 类别 | 集中覆盖的 Verilog-2005 语法特性 |
| :--- | :---: | :--- |
| [`./st01_lexical_decl_and_ranges.v`](./st01_lexical_decl_and_ranges.v) | 可综合压测 | `` `begin_keywords "1364-2005" ``、`` `default_nettype none ``、宏与条件编译、多进制/有符号字面量、**大端 `[0:7]`**、**非零偏移 `uwire [11:4]`**、孤立死代码线网。 |
| [`./st02_expr_signed_ctx_and_slices.v`](./st02_expr_signed_ctx_and_slices.v) | 可综合压测 | 全 6 种一元归约、`~^`、`===`/`!==`、**无符号传染陷阱**、`>>>` vs `>>`、拼接左值 5-bit 上下文加法、有符号 `/` 与 `%`、`{2{...}}`、动态 `+:`/`-:` 读写。 |
| [`./st03_proc_cases_loops_and_funcs.v`](./st03_proc_cases_loops_and_funcs.v) | 可综合压测 | 常量 `function`、传统/ANSI `function automatic`、显式敏感列表、阻塞赋值顺序覆盖链（SSA）、`case`/`casez`/`casex`、递减 `for` 与 `repeat (3)`。 |
| [`./st04_seq_clocks_resets_and_beacon.v`](./st04_seq_clocks_resets_and_beacon.v) | 可综合压测 | 零数据输入自激 4-bit LFSR 信标、孤立时序寄存器、同步复位、异步高/低有效双复位 + 左值拼接 `<=`、`always @(negedge clk)`。 |
| [`./st05_mem2d_and_tribus.v`](./st05_mem2d_and_tribus.v) | 可综合压测 | 解包二维寄存器堆 `reg [7:0] rf_mem [0:3]`、异步双端口读、**多驱动三态总线 `tri [7:0]`**（`'bz` 悬浮与双驱冲突产 `'bx`）。 |
| [`./st06_generate_and_port_adapt_top.v`](./st06_generate_and_port_adapt_top.v) | 可综合压测 | `$clog2`、`2 ** EXP`、**裸 `for`/`if`/`case` 生成块**、`defparam`、悬空输出端口、跨模块端口位宽与符号失配扩展/截断。 |
| [`./tb_syntax_tests.v`](./tb_syntax_tests.v) | 仿真测试台 | 在 `iverilog -g2005 -Wall` 下对 `st01`–`st06` 全部边界行为执行自动断言校验（`err_cnt=0`）。 |
| [`./ns01_fifo_guard_debug.v`](./ns01_fifo_guard_debug.v) | 伴随 Debug & `$stop` | `` `ifdef ENABLE_DEBUG `` 包裹 `$display`、`$time` 与上溢/下溢 `$stop` 停机断言，以及 `#1` NBA 延时宏剥离。 |
| [`./ns02_sim_only_lut_ip.v`](./ns02_sim_only_lut_ip.v) + [`./lut_rom.hex`](./lut_rom.hex) + [`./lut_mask.bin`](./lut_mask.bin) | 仿真版/黑箱 IP | `initial` 初值、`$readmemh`（含注释、`@04` 跳址未初始化 `'bx` 槽位与部分 `'bx` 字 `fx`）、`$readmemb`、`specify ... endspecify` 及空壳黑箱声明。 |
| [`./tb_ns01_ns02.v`](./tb_ns01_ns02.v) | 仿真测试台 | 对 `ns01` 与 `ns02` 进行控制台日志及四态读回逐拍对拍校验。 |
| [`./ns03_tb_force_and_task.v`](./ns03_tb_force_and_task.v) | 闭环 TB & `force` | `forever #5 clk = ~clk`、多拍行为级 `task send_req`、`wait (ack_done == 1'b1)`、`force`/`release` 故障注入、`$strobe`、`$dumpfile`/`$dumpvars` 与 `$finish`。 |
