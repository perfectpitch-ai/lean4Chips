# `./cases/minimal/lean_tb/` — 极简验证集 Lean 翻译 Testbench 与有限向量形式化验证目录（`MinimalTb`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "MinimalTb"` 的源码根，承载从 [`../tb/`](../tb/AGENTS.md) 翻译而来的不可综合 Testbench 模型。本目录按需导入 `Verilog05.NonSynth`、`Verilog05.SysTasks` 与被测 [`../lean_rtl/`](../lean_rtl/AGENTS.md) 模块，保持主硬件 `lean_rtl/` 100% 纯可综合零污染。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 已落盘文件

- [`./TbMinVecMaxMerge_Tb.lean`](./TbMinVecMaxMerge_Tb.lean)：将 [`../tb/tb_min_vec_max_merge.v`](../tb/tb_min_vec_max_merge.v) 与 [`../tb/min_vec_max_merge_vecs.hex`](../tb/min_vec_max_merge_vecs.hex) 翻译至 Lean 4，通过 `#guard` 实现与 `iverilog` 100% 逐字符一致的控制台日志互锁，并以纯内核 `by decide` 证明全程零 `$stop`、零错误 `$finish` 的有限向量安全定理（`tb_no_stop_triggered` / `tb_finishes_with_zero_errors`），同时演示单通道 $2^{16}$ 组合的半符号化向量升维验证定理（`tb_vec0_symbolic_lane2_sweep`）。
