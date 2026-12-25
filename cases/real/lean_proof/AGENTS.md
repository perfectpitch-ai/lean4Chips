# `./cases/real/lean_proof/` — 真实开源 RTL 稳态签名与证明目录（`RealProof`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "RealProof"` 的源码根，汇合 `RealRtl` 与 `RealSpec`，按完全统一的稳态锁定定理签名完成全部 10 个真实流片级开源模块的 `env_realizable`（非空真见证）与 `satisfies_spec`（核心满足性定理）证明（全部零 `sorry`）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单

1. [`SyncReset_Proof.lean`](./SyncReset_Proof.lean)
2. [`ServAligner_Proof.lean`](./ServAligner_Proof.lean)
3. [`ServAlu_Proof.lean`](./ServAlu_Proof.lean)
4. [`PriorityEncoder_Proof.lean`](./PriorityEncoder_Proof.lean)
5. [`ServBufreg_Proof.lean`](./ServBufreg_Proof.lean)
6. [`AxisFrameLen_Proof.lean`](./AxisFrameLen_Proof.lean)
7. [`UartTx_Proof.lean`](./UartTx_Proof.lean)
8. [`UartRx_Proof.lean`](./UartRx_Proof.lean)
9. [`AxisCrosspoint_Proof.lean`](./AxisCrosspoint_Proof.lean)
10. [`ServCsr_Proof.lean`](./ServCsr_Proof.lean)
