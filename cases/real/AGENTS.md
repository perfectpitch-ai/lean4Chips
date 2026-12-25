# `./cases/real/` — 10 个真实流片级开源 RTL 模块四文件全并行验证集

本目录收纳源自 `olofk/serv`、`alexforencich/verilog-axis` 与 `alexforencich/verilog-uart` 的 **10 个真实可综合开源 Verilog-2005 模块**，已**100% 按新四文件并行工作流（`_Ports` / `_Rtl` / `_Spec` / `_Proof`）**完成全部 40 个 Lean 4 文件（10 × 4）的重构与零 `sorry` 形式化验证。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 1. 五大标准子目录索引

| 子目录 | 入口文件 | Lake 目标 | 说明 |
| :--- | :--- | :---: | :--- |
| [`./rtl/`](./rtl/) | [`./rtl/AGENTS.md`](./rtl/AGENTS.md) | — | 10 个独立可综合的开源流片级 `.v` 模块源码。 |
| [`./lean_ports/`](./lean_ports/) | [`./lean_ports/AGENTS.md`](./lean_ports/AGENTS.md) | `RealPorts` | 10 个 `<Mod>_Ports.lean` 共享参数与端口契约文件（`Params`、`InputPorts`、`OutputPorts`）。 |
| [`./lean_rtl/`](./lean_rtl/) | [`./lean_rtl/AGENTS.md`](./lean_rtl/AGENTS.md) | `RealRtl` | 10 个 `<Mod>_Rtl.lean` 纯硬件实现文件（`def rtl`，零规格、零定理）。 |
| [`./lean_spec/`](./lean_spec/) | [`./lean_spec/AGENTS.md`](./lean_spec/AGENTS.md) | `RealSpec` | 10 个 `<Mod>_Spec.lean` 纯引脚黑盒规格文件（与 `lean_rtl` 完全解耦并行编译，统一暴露 `valid_params`、`assume_env`、`spec`）。 |
| [`./lean_proof/`](./lean_proof/) | [`./lean_proof/AGENTS.md`](./lean_proof/AGENTS.md) | `RealProof` | 10 个 `<Mod>_Proof.lean` 稳态锁定签名证明文件（全部证毕 `env_realizable` 与 `satisfies_spec`，零 `sorry`）。 |

---

## 2. 十组真实开源模块四件套总表

| 序号 | 模块命名空间 | Verilog RTL | `_Ports` | `_Rtl` | `_Spec` | `_Proof` |
| :---: | :--- | :--- | :--- | :--- | :--- | :--- |
| 1 | `SyncReset` | [`sync_reset.v`](./rtl/sync_reset.v) | [`SyncReset_Ports.lean`](./lean_ports/SyncReset_Ports.lean) | [`SyncReset_Rtl.lean`](./lean_rtl/SyncReset_Rtl.lean) | [`SyncReset_Spec.lean`](./lean_spec/SyncReset_Spec.lean) | [`SyncReset_Proof.lean`](./lean_proof/SyncReset_Proof.lean) |
| 2 | `ServAligner` | [`serv_aligner.v`](./rtl/serv_aligner.v) | [`ServAligner_Ports.lean`](./lean_ports/ServAligner_Ports.lean) | [`ServAligner_Rtl.lean`](./lean_rtl/ServAligner_Rtl.lean) | [`ServAligner_Spec.lean`](./lean_spec/ServAligner_Spec.lean) | [`ServAligner_Proof.lean`](./lean_proof/ServAligner_Proof.lean) |
| 3 | `ServAlu` | [`serv_alu.v`](./rtl/serv_alu.v) | [`ServAlu_Ports.lean`](./lean_ports/ServAlu_Ports.lean) | [`ServAlu_Rtl.lean`](./lean_rtl/ServAlu_Rtl.lean) | [`ServAlu_Spec.lean`](./lean_spec/ServAlu_Spec.lean) | [`ServAlu_Proof.lean`](./lean_proof/ServAlu_Proof.lean) |
| 4 | `PriorityEncoder` | [`priority_encoder.v`](./rtl/priority_encoder.v) | [`PriorityEncoder_Ports.lean`](./lean_ports/PriorityEncoder_Ports.lean) | [`PriorityEncoder_Rtl.lean`](./lean_rtl/PriorityEncoder_Rtl.lean) | [`PriorityEncoder_Spec.lean`](./lean_spec/PriorityEncoder_Spec.lean) | [`PriorityEncoder_Proof.lean`](./lean_proof/PriorityEncoder_Proof.lean) |
| 5 | `ServBufreg` | [`serv_bufreg.v`](./rtl/serv_bufreg.v) | [`ServBufreg_Ports.lean`](./lean_ports/ServBufreg_Ports.lean) | [`ServBufreg_Rtl.lean`](./lean_rtl/ServBufreg_Rtl.lean) | [`ServBufreg_Spec.lean`](./lean_spec/ServBufreg_Spec.lean) | [`ServBufreg_Proof.lean`](./lean_proof/ServBufreg_Proof.lean) |
| 6 | `AxisFrameLen` | [`axis_frame_len.v`](./rtl/axis_frame_len.v) | [`AxisFrameLen_Ports.lean`](./lean_ports/AxisFrameLen_Ports.lean) | [`AxisFrameLen_Rtl.lean`](./lean_rtl/AxisFrameLen_Rtl.lean) | [`AxisFrameLen_Spec.lean`](./lean_spec/AxisFrameLen_Spec.lean) | [`AxisFrameLen_Proof.lean`](./lean_proof/AxisFrameLen_Proof.lean) |
| 7 | `UartTx` | [`uart_tx.v`](./rtl/uart_tx.v) | [`UartTx_Ports.lean`](./lean_ports/UartTx_Ports.lean) | [`UartTx_Rtl.lean`](./lean_rtl/UartTx_Rtl.lean) | [`UartTx_Spec.lean`](./lean_spec/UartTx_Spec.lean) | [`UartTx_Proof.lean`](./lean_proof/UartTx_Proof.lean) |
| 8 | `UartRx` | [`uart_rx.v`](./rtl/uart_rx.v) | [`UartRx_Ports.lean`](./lean_ports/UartRx_Ports.lean) | [`UartRx_Rtl.lean`](./lean_rtl/UartRx_Rtl.lean) | [`UartRx_Spec.lean`](./lean_spec/UartRx_Spec.lean) | [`UartRx_Proof.lean`](./lean_proof/UartRx_Proof.lean) |
| 9 | `AxisCrosspoint` | [`axis_crosspoint.v`](./rtl/axis_crosspoint.v) | [`AxisCrosspoint_Ports.lean`](./lean_ports/AxisCrosspoint_Ports.lean) | [`AxisCrosspoint_Rtl.lean`](./lean_rtl/AxisCrosspoint_Rtl.lean) | [`AxisCrosspoint_Spec.lean`](./lean_spec/AxisCrosspoint_Spec.lean) | [`AxisCrosspoint_Proof.lean`](./lean_proof/AxisCrosspoint_Proof.lean) |
| 10 | `ServCsr` | [`serv_csr.v`](./rtl/serv_csr.v) | [`ServCsr_Ports.lean`](./lean_ports/ServCsr_Ports.lean) | [`ServCsr_Rtl.lean`](./lean_rtl/ServCsr_Rtl.lean) | [`ServCsr_Spec.lean`](./lean_spec/ServCsr_Spec.lean) | [`ServCsr_Proof.lean`](./lean_proof/ServCsr_Proof.lean) |
