# `./cases/lean/ModuleCases/` — 全栈 `Module` 实例化 RTL 模型与跨周期验证清单

本子目录将 [`../../verilog/`](../../verilog/AGENTS.md) 中的全部 10 个开源可综合 Verilog-2005 模块，严格以 **`Module InPorts OutPorts`** 顶层实例化并自顶向下调用 `Logic`（`assign`、`always_star`、`always_posedge`、`always_posedge_rst`）与 `Signal`（`wire`、`reg`）完成映射与形式化验证（同时对照 [`../../lean_ref/GoldenCases/`](../../lean_ref/GoldenCases/AGENTS.md) 证明了无限周期 `∀ t : Nat` 全轨迹等价）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 模块与双轨形式化验证清单（全部零 `sorry`）

| 序号 | `Module` 实现文件 | 对照 Verilog | 自顶向下框架调用要点 | 已证纯端口跨周期黑盒定理 & Golden 全轨迹等价定理 |
| :---: | :--- | :--- | :--- | :--- |
| 1 | [`SyncReset.lean`](./SyncReset.lean) | [`sync_reset.v`](../../verilog/sync_reset.v) | `Module` → `always_posedge_rst` + `reg N` + `assign` + `wire 1` | `sync_reset_mod_async_assert`、`sync_reset_mod_release_spec`、`sync_reset_equiv_golden` |
| 2 | [`ServAligner.lean`](./ServAligner.lean) | [`serv_aligner.v`](../../verilog/serv_aligner.v) | `Module` → 双独立 `always_posedge`（`reg 16`, `reg 1`）+ 6 条 `assign` `wire` | `serv_aligner_mod_aligned_temporal_spec`、`serv_aligner_mod_misaligned_temporal_spec`（3 拍跨字重组）、`serv_aligner_equiv_golden` |
| 3 | [`ServAlu.lean`](./ServAlu.lean) | [`serv_alu.v`](../../verilog/serv_alu.v) | `Module` → `always_posedge` + 多路 `assign` `wire W` + `repBit` + `add3Ctx` | `serv_alu_mod_w4_bool_spec`、`serv_alu_mod_w4_two_cycle_cmp_spec`（预装借位跨拍比较 `==`/`ult`/`slt`）、`serv_alu_equiv_golden` |
| 4 | [`PriorityEncoder.lean`](./PriorityEncoder.lean) | [`priority_encoder.v`](../../verilog/priority_encoder.v) | `Module` → `UnpackedArray LEVELS (wire HALF_W)` + `generateFold` + `assign` | `priority_encoder_mod_w8_msb_spec`、`priority_encoder_mod_w8_lsb_spec`、`priority_encoder_w4/w8_equiv_golden` |
| 5 | [`ServBufreg.lean`](./ServBufreg.lean) | [`serv_bufreg.v`](../../verilog/serv_bufreg.v) | **单一参数化 `Module`** 封装 `W=1` 与 `W=4` 生成分支局部 `reg`（`lsb`, `data_tail`）与 `+:` `assign` | `serv_bufreg_mod_word_aligned_spec`、`serv_bufreg_mod_w4_shift_and_tap_spec`、`serv_bufreg_w4_equiv_golden` |
| 6 | [`AxisFrameLen.lean`](./AxisFrameLen.lean) | [`axis_frame_len.v`](../../verilog/axis_frame_len.v) | `Module` → `always_star`（含 `vfor` `integer`）+ `always_posedge` + `assign` | `axis_frame_len_mod_two_beat_frame_temporal_spec`（4 拍完整帧计数与自动归零）、`axis_frame_len_equiv_golden` |
| 7 | [`UartTx.lean`](./UartTx.lean) | [`uart_tx.v`](../../verilog/uart_tx.v) | `Module` → `always_posedge`（6 路带初值 `reg`）+ 3 条 `assign` `wire` | `uart_tx_mod_reset_handshake_start_temporal_spec`、`uart_tx_equiv_golden` |
| 8 | [`UartRx.lean`](./UartRx.lean) | [`uart_rx.v`](../../verilog/uart_rx.v) | `Module` → `always_posedge`（9 路带初值 `reg`）+ 5 条 `assign` `wire` | `uart_rx_mod_reset_and_start_detect_temporal_spec`、`uart_rx_equiv_golden` |
| 9 | [`AxisCrosspoint.lean`](./AxisCrosspoint.lean) | [`axis_crosspoint.v`](../../verilog/axis_crosspoint.v) | `Module` → `always_posedge`（`vfor 4` 动态 `+:` 15 路 `reg`）+ 7 条 `assign` | `axis_crosspoint_mod_two_cycle_pipeline_spec`（任意拍 `t ↦ t+2` 4×4 全通道精确路由）、`axis_crosspoint_equiv_golden` |
| 10 | [`ServCsr.lean`](./ServCsr.lean) | [`serv_csr.v`](../../verilog/serv_csr.v) | `Module` → 区分 `output reg o_new_irq` 与 `output wire o_csr_in, o_q` + `always_posedge` + `assign` | `serv_csr_mod_w4_alu_spec`、`serv_csr_mod_blackbox_trap_mret_roundtrip_spec`（4 拍纯引脚写 MIE→Trap→MRET→读回验证）、`serv_csr_equiv_golden` |
| 11 | [`UartLoopback.lean`](./UartLoopback.lean) | 跨模块嵌套集成 (`uart_tx` + `uart_rx`) | 顶层父 `Module` 通过 `Module.instantiate` 与 `portWire` 嵌套互连 `u_tx` 与 `u_rx` | 编译期 `#guard` 验证跨 93 个时钟周期的 8N1 字节 `0xA5` 串行线网收发闭环 |
