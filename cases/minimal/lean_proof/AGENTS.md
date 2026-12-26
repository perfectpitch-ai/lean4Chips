# `./cases/minimal/lean_proof/` — 极简验证集稳态签名与证明目录（`MinimalProof`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "MinimalProof"` 的源码根，汇合只读的 [`../lean_rtl/`](../lean_rtl/AGENTS.md)、[`../lean_spec/`](../lean_spec/AGENTS.md) 与顶层公共定理库 [`../../../theorems/`](../../../theorems/AGENTS.md)，证明锁定的 `env_realizable` 与 `satisfies_spec` 必考定理。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 已落盘文件

- [`./MinSeqCounter_Proof.lean`](./MinSeqCounter_Proof.lean)：通过参数位宽归一化与单拍状态抽象免归纳位级判定（`v05_decide` + `bv_decide`），完整闭合 `MinSeqCounter` 的 `env_realizable` 与 `satisfies_spec`（零 `sorry`、零 `axiom`）。
- [`./MinVecMaxMerge_Proof.lean`](./MinVecMaxMerge_Proof.lean)：证明局部单通道引理 `elem_max_correct`，并复用 `Theorems_BitSlice.generateFold_lane_readback` 闭合任意参数 `p : Params` 下的 `env_realizable` 与 `satisfies_spec`（纯内核 `C3` 级证明，零 `sorry`）。
- [`./MinClampUnit_Proof.lean`](./MinClampUnit_Proof.lean)：通过参数位宽归一化（`WIDTH = 8`）与单拍四态双 `BitVec` 平面位级判定（`v05_decide` + `bv_decide`），完整闭合 `MinClampUnit` 的 `env_realizable` 与 `satisfies_spec`（零 `sorry`、零 `axiom`）。
- [`./MinNestClampAcc_Proof.lean`](./MinNestClampAcc_Proof.lean)：通过黑盒契约组合复用双实例子模块已证定理 `MinClampUnit.satisfies_spec`（不展开 `MinClampUnit.rtl`）、抽象子模块输出信号束与父模块寄存器历史状态后交 `v05_decide` 判定，完整闭合分层父模块 `MinNestClampAcc` 的 `env_realizable` 与 `satisfies_spec`（零 `sorry`、零 `axiom`）。
