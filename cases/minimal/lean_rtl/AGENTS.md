# `./cases/minimal/lean_rtl/` — 极简验证集扁平化 `Lean-RTL` 模型目录

本目录是顶层 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "MinimalCases"` 的源码根目录（`srcDir = "cases/minimal/lean_rtl"`），直接平铺存放与 [`../rtl/`](../rtl/AGENTS.md) 6 个极简 `.v` 模块一一对应的 Lean 4 硬件模型。所有文件均通过 `import Verilog05.Prelude` 构建在 [`../../../basic/Verilog05/`](../../../basic/Verilog05/AGENTS.md) 底座之上。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 模块清单

1. [`MinCombAlu.lean`](./MinCombAlu.lean)（对照 [`../rtl/min_comb_alu.v`](../rtl/min_comb_alu.v)）：参数化有符号组合 ALU 模型及加减互逆/算术右移符号保持自检定理。
2. [`MinCombLoopGen.lean`](./MinCombLoopGen.lean)（对照 [`../rtl/min_comb_loop_gen.v`](../rtl/min_comb_loop_gen.v)）：`genvar` 位反转、`integer` 循环置位计数与 `casez` 前导 1 检测模型及自检定理。
3. [`MinSeqCounter.lean`](./MinSeqCounter.lean)（对照 [`../rtl/min_seq_counter.v`](../rtl/min_seq_counter.v)）：同步复位饱和计数器模型及基于 `always_posedge_invariant` 的全局安全定理。
4. [`MinSeqAsyncAcc.lean`](./MinSeqAsyncAcc.lean)（对照 [`../rtl/min_seq_async_acc.v`](../rtl/min_seq_async_acc.v)）：异步低有效复位多寄存器流水累加模型及当拍即时清零定理。
5. [`MinHierMac.lean`](./MinHierMac.lean)（对照 [`../rtl/min_hier_mac.v`](../rtl/min_hier_mac.v)）：两级父子模块嵌套乘累加模型及 `v05_decide` 单步规格定理。
6. [`MinVecMaxMerge.lean`](./MinVecMaxMerge.lean)（对照 [`../rtl/min_vec_max_merge.v`](../rtl/min_vec_max_merge.v)）：**纯 `Lean-RTL` 范式标杆模块**——仅包含端口结构体 `VecMaxIn`/`VecMaxOut`、单元素最大值子函数 `def elem_max`、顶层硬件模块 `def min_vec_max_merge`（基于 `Module.mk` + `assign` + `generateFold`）与 3 拍 `#guard` 自检；其 `Lean-SPEC` 定义、辅助小定理与最终正确性证明独立存放于 [`../lean_spec/MinVecMaxMergeSpec.lean`](../lean_spec/MinVecMaxMergeSpec.lean)。
