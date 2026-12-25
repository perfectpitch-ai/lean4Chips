# `./cases/real/lean_rtl/` — 真实开源 RTL 纯硬件实现目录（`RealRtl`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "RealRtl"` 的源码根，平铺存放全部 10 个真实开源模块的纯硬件 `Module` 实现（统一暴露 `def rtl`，仅导入对应的 `<Mod>_Ports`，不含任何规格命题或定理证明）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单

1. [`SyncReset_Rtl.lean`](./SyncReset_Rtl.lean)
2. [`ServAligner_Rtl.lean`](./ServAligner_Rtl.lean)
3. [`ServAlu_Rtl.lean`](./ServAlu_Rtl.lean)
4. [`PriorityEncoder_Rtl.lean`](./PriorityEncoder_Rtl.lean)
5. [`ServBufreg_Rtl.lean`](./ServBufreg_Rtl.lean)
6. [`AxisFrameLen_Rtl.lean`](./AxisFrameLen_Rtl.lean)
7. [`UartTx_Rtl.lean`](./UartTx_Rtl.lean)
8. [`UartRx_Rtl.lean`](./UartRx_Rtl.lean)
9. [`AxisCrosspoint_Rtl.lean`](./AxisCrosspoint_Rtl.lean)
10. [`ServCsr_Rtl.lean`](./ServCsr_Rtl.lean)
