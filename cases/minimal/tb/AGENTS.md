# `./cases/minimal/tb/` — 极简验证集独立 Verilog-2005 Testbench 与测试向量目录

本目录存放面向 [`../rtl/`](../rtl/AGENTS.md) 可综合模块的独立非可综合 Verilog-2005 自检测试台（Testbench）与外部激励镜像文件，用于验证不可综合语法底座（`Verilog05.SysTasks` + `Verilog05.NonSynth`）对有限向量验证的映射能力，并与 [`../lean_tb/`](../lean_tb/AGENTS.md) 中的 Lean 翻译测试台进行逐字符控制台输出对拍及内核定理互锁。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单

- [`./min_vec_max_merge_vecs.hex`](./min_vec_max_merge_vecs.hex)：供 `$readmemh` 加载的 6 组 96 位打包测试向量（`{v1[31:0], v2[31:0], exp_v3[31:0]}`，含无符号最高位边界与第 5 组单通道四态 `'bx` 隔离测试向量）。
- [`./tb_min_vec_max_merge.v`](./tb_min_vec_max_merge.v)：针对 [`../rtl/min_vec_max_merge.v`](../rtl/min_vec_max_merge.v) 的独立自检 Testbench，综合覆盖 `` `timescale ``、`initial`、`forever #5 clk = ~clk`、`$dumpfile`/`$dumpvars`、`$readmemh`、带 `@(posedge clk)` 的行为级 `task`、`$time`、`$display`（`%0d`/`%h`）、四态全等不等判定 `!==`、异常断言 `$stop`、`force`/`release` 强制覆写与恢复，以及 `$finish`。
