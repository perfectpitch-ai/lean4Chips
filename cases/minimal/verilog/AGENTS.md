# `./cases/minimal/verilog/` — 极简组合/时序验证 Verilog-2005 源码集

本子目录存放专门编写的 5 个单文件自包含、极简可综合 Verilog-2005（`.v`）模块（每个约 30–50 行，含简短英文结构标签注释），供与 [`../lean/MinimalCases/`](../lean/MinimalCases/AGENTS.md) 中的 Lean 4 代码做逐行对照。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单

1. [`min_comb_alu.v`](./min_comb_alu.v)：参数化有符号纯组合算术逻辑单元（覆盖 `wire signed`、`reg signed`、`always @(*)`、`case`、`>>>`、`assign`）。
2. [`min_comb_loop_gen.v`](./min_comb_loop_gen.v)：位反转、置位计数与前导 1 检测纯组合模块（覆盖 `uwire`、`$clog2`、`genvar` + `generate for`、`integer` + 过程 `for` 循环、`casez` 通配符）。
3. [`min_seq_counter.v`](./min_seq_counter.v)：带同步高有效复位、并行加载与上限饱和保护的计数器（覆盖 `always @(posedge clk)` 自反馈环与组合 `assign` 交互）。
4. [`min_seq_async_acc.v`](./min_seq_async_acc.v)：带异步低有效复位的采样与累加流水单元（覆盖 `always @(posedge clk or negedge rst_n)` 多寄存器并发非阻塞赋值 `<=`）。
5. [`min_hier_mac.v`](./min_hier_mac.v)：单文件两级父子模块嵌套乘累加单元（顶层 `min_hier_mac` 例化纯组合子模块 `min_child_scaled_add`，覆盖模块嵌套与端口位宽适配）。
