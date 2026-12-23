# `./cases/minimal/lean/MinimalCases/` — 极简对照 Lean 4 模型与定理证明实现

本子目录中的所有模块均通过 `import Verilog05.Prelude` 与 `open Verilog05` 构建在 [`../../../../basic/Verilog05/`](../../../../basic/Verilog05/AGENTS.md) 底座之上，注释遵循中文规范（仅保留所对照的 Verilog 原句引用）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 模块与已证定理清单

1. [`MinCombAlu.lean`](./MinCombAlu.lean)（对照 [`../../verilog/min_comb_alu.v`](../../verilog/min_comb_alu.v)）
   - **已证定理**：`alu_add_sub_inverse`（二值有符号加减互逆还原）、`alu_ashr_preserves_negative`（负有符号数算术右移符号保持）。
2. [`MinCombLoopGen.lean`](./MinCombLoopGen.lean)（对照 [`../../verilog/min_comb_loop_gen.v`](../../verilog/min_comb_loop_gen.v)）
   - **已证定理**：`bit_reverse_involutive`（`genvar` 位反转在全四态空间上的严格对合性）、`popcount_bound_and_valid_iff_nonzero`（`integer` 循环置位计数上界 `≤ 4` 及 `casez` 有效标志与非零输入的充要等价性）。
3. [`MinSeqCounter.lean`](./MinSeqCounter.lean)（对照 [`../../verilog/min_seq_counter.v`](../../verilog/min_seq_counter.v)）
   - **已证定理**：`counter_step_preserves_bound`（单步状态转移安全引理）、`counter_global_safety`（基于 `always_posedge_invariant` 证明第 `0` 拍复位后，在无限周期 `∀ t ≥ 1` 上计数值恒为无 `'bx` 二值态且永不超过饱和上限 `lim`）。
4. [`MinSeqAsyncAcc.lean`](./MinSeqAsyncAcc.lean)（对照 [`../../verilog/min_seq_async_acc.v`](../../verilog/min_seq_async_acc.v)）
   - **已证定理**：`async_reset_immediate_clear`（证明无论在首个时钟沿前的 `t = 0` 还是任意运行周期 `t = k + 1`，只要 `rst_n t = 0`，三个并发寄存器当拍立即清零）。
5. [`MinHierMac.lean`](./MinHierMac.lean)（对照 [`../../verilog/min_hier_mac.v`](../../verilog/min_hier_mac.v)）
   - **已证定理**：`hier_mac_step_spec`（使用 `v05_decide` 一键证明父模块 `min_hier_mac` 嵌套调用子模块 `min_child_scaled_add` 并经 `portConn` 适配后的单步乘累加精确算术规格）。
