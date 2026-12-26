# `./cases/minimal/lean_rtl/` — 极简验证集纯硬件实现目录（`MinimalRtl`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "MinimalRtl"` 的源码根，仅依赖 [`../lean_ports/`](../lean_ports/AGENTS.md) 与 `Verilog05.Prelude`，存放纯硬件实现 `<Mod>_Rtl.lean`（暴露标准入口 `def rtl`，不含任何规格或证明定理；旧版单文件 `.lean` 已清理待重跑）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 已落盘文件

- [`./MinVecMaxMerge_Rtl.lean`](./MinVecMaxMerge_Rtl.lean)：对照 [`../rtl/min_vec_max_merge.v`](../rtl/min_vec_max_merge.v) 实现单通道子函数 `def elem_max`、顶层模块 `def rtl` 及 3 拍 `#guard` 仿真互锁校验。
- [`./MinSeqCounter_Rtl.lean`](./MinSeqCounter_Rtl.lean)：对照 [`../rtl/min_seq_counter.v`](../rtl/min_seq_counter.v) 实现同步复位/并行加载/饱和自增计数器 `def rtl` 及 8 拍 `#guard` 四态波形互锁校验。
- [`./MinClampUnit_Rtl.lean`](./MinClampUnit_Rtl.lean)：对照 [`../rtl/min_nest_clamp_acc.v`](../rtl/min_nest_clamp_acc.v) 实现子模块无符号上限钳位器 `def rtl` 及 `#guard` 互锁校验。
- [`./MinNestClampAcc_Rtl.lean`](./MinNestClampAcc_Rtl.lean)：对照 [`../rtl/min_nest_clamp_acc.v`](../rtl/min_nest_clamp_acc.v) 通过 `Module.instantiate` + `portWire` 双例化 `MinClampUnit.rtl` 实现层次化双通道钳位求和模块 `def rtl` 及 6 拍 `#guard` 四态波形互锁校验。
