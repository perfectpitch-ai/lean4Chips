# `./cases/minimal/rtl/` — 极简验证集 Verilog-2005 RTL 源码与测试台

本子目录存放专门编写的 7 个单文件自包含、极简可综合 Verilog-2005（`.v`）模块及统一对拍仿真测试台，供与 [`../lean_rtl/`](../lean_rtl/AGENTS.md) 中的 `Lean-RTL` 模型及 [`../lean_spec/`](../lean_spec/AGENTS.md) 中的 `Lean-SPEC` 规格证明做逐行对照。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单

1. [`min_comb_alu.v`](./min_comb_alu.v)：参数化有符号纯组合算术逻辑单元（覆盖 `wire signed`、`reg signed`、`always @(*)`、`case`、`>>>`、`assign`）。
2. [`min_comb_loop_gen.v`](./min_comb_loop_gen.v)：位反转、置位计数与前导 1 检测纯组合模块（覆盖 `uwire`、`$clog2`、`genvar` + `generate for`、`integer` + 过程 `for` 循环、`casez` 通配符）。
3. [`min_seq_counter.v`](./min_seq_counter.v)：带同步高有效复位、并行加载与上限饱和保护的计数器（覆盖 `always @(posedge clk)` 自反馈环与组合 `assign` 交互）。
4. [`min_seq_async_acc.v`](./min_seq_async_acc.v)：带异步低有效复位的采样与累加流水单元（覆盖 `always @(posedge clk or negedge rst_n)` 多寄存器并发非阻塞赋值 `<=`）。
5. [`min_hier_mac.v`](./min_hier_mac.v)：单文件两级父子模块嵌套乘累加单元（顶层 `min_hier_mac` 例化纯组合子模块 `min_child_scaled_add`，覆盖模块嵌套与端口位宽适配）。
6. [`min_vec_max_merge.v`](./min_vec_max_merge.v)：参数化向量逐元素最大值合并模块（输入长度为 `N`、元素位宽为 `ELEM_W` 的向量 `v1, v2`，通过 `generate for` + `+:` 切片与单元素比较输出逐元素取最大值的向量 `v3`）。
7. [`min_nest_clamp_acc.v`](./min_nest_clamp_acc.v)：参数化两级模块嵌套双通道钳位求和流水模块（子模块 `min_clamp_unit` 执行无符号上限钳位与超限标志检测；父模块 `min_nest_clamp_acc` 双例化 `u_clamp_a` / `u_clamp_b`，输出组合或标志 `any_clamped` 并在上升沿锁存零扩展双通道钳位和 `sum_q`）。
8. [`tb_verify_all.v`](./tb_verify_all.v)：使用与 Lean `#eval` / `#guard` 完全一致的激励向量对上述 7 个模块进行一键 `iverilog -g2005` 四态波形比对的仿真测试台。
