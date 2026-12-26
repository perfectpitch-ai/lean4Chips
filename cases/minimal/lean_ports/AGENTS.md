# `./cases/minimal/lean_ports/` — 极简验证集端口与参数契约目录（`MinimalPorts`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "MinimalPorts"` 的源码根，存放翻译器从 [`../rtl/`](../rtl/AGENTS.md) 提取的共享接口契约 `<Mod>_Ports.lean`（在 `namespace <Mod>` 下统一定义 `Params`、`InputPorts`、`OutputPorts`）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 已落盘文件

- [`./MinVecMaxMerge_Ports.lean`](./MinVecMaxMerge_Ports.lean)：对照 [`../rtl/min_vec_max_merge.v`](../rtl/min_vec_max_merge.v) 定义 `MinVecMaxMerge.Params`（`N := 4, ELEM_W := 8`）、`InputPorts` 与 `OutputPorts`。
- [`./MinSeqCounter_Ports.lean`](./MinSeqCounter_Ports.lean)：对照 [`../rtl/min_seq_counter.v`](../rtl/min_seq_counter.v) 定义 `MinSeqCounter.Params`（`WIDTH := 4`）、`InputPorts`（`rst, en, load, load_val, limit`）与 `OutputPorts`（`count : reg p.WIDTH, at_limit : wire 1`）。
- [`./MinClampUnit_Ports.lean`](./MinClampUnit_Ports.lean)：对照 [`../rtl/min_nest_clamp_acc.v`](../rtl/min_nest_clamp_acc.v) 子模块定义 `MinClampUnit.Params`（`WIDTH := 8`）、`InputPorts`（`din, hi_lim`）与 `OutputPorts`（`dout, clamped`）。
- [`./MinNestClampAcc_Ports.lean`](./MinNestClampAcc_Ports.lean)：对照 [`../rtl/min_nest_clamp_acc.v`](../rtl/min_nest_clamp_acc.v) 顶层父模块定义 `MinNestClampAcc.Params`（`WIDTH := 8`）、`InputPorts`（`rst, en, a, b, hi_lim`）与 `OutputPorts`（`any_clamped : wire 1, sum_q : reg (p.WIDTH + 1)`）。
