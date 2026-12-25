# `./cases/real/lean_ports/` — 真实开源 RTL 端口与参数契约目录（`RealPorts`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "RealPorts"` 的源码根，平铺存放全部 10 个真实开源模块的唯一参数与端口契约（`Params`、`InputPorts`、`OutputPorts`）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单

1. [`SyncReset_Ports.lean`](./SyncReset_Ports.lean)（`N := 2`）
2. [`ServAligner_Ports.lean`](./ServAligner_Ports.lean)（无参数 32 位 Wishbone 取指对齐端口）
3. [`ServAlu_Ports.lean`](./ServAlu_Ports.lean)（`W := 1` 参数化串行 ALU 端口）
4. [`PriorityEncoder_Ports.lean`](./PriorityEncoder_Ports.lean)（`WIDTH := 4, LSB_HIGH_PRIORITY := false`，含 `clog2 WIDTH` 编码输出）
5. [`ServBufreg_Ports.lean`](./ServBufreg_Ports.lean)（`MDU := 0, W := 1`）
6. [`AxisFrameLen_Ports.lean`](./AxisFrameLen_Ports.lean)（`DATA_WIDTH := 32, KEEP_ENABLE := true, KEEP_WIDTH := 4, LEN_WIDTH := 16`）
7. [`UartTx_Ports.lean`](./UartTx_Ports.lean)（`DATA_WIDTH := 8`）
8. [`UartRx_Ports.lean`](./UartRx_Ports.lean)（`DATA_WIDTH := 8`）
9. [`AxisCrosspoint_Ports.lean`](./AxisCrosspoint_Ports.lean)（全 12 参数 + 派生选择器位宽 `CL_S_COUNT := clog2 S_COUNT`）
10. [`ServCsr_Ports.lean`](./ServCsr_Ports.lean)（`RESET_STRATEGY := "MINI", W := 1` + `CSR_SOURCE_*` 接口操作码常量，保留 `o_new_irq : reg 1`）
