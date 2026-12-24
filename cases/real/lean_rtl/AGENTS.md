# `./cases/real/lean_rtl/` — 真实开源 RTL 扁平化自顶向下 `Module` 模型库

本子目录是顶层 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "ModuleCases"` 的源码根目录（`srcDir = "cases/real/lean_rtl"`），与 [`../rtl/`](../rtl/AGENTS.md)（10 个原始开源 `.v` RTL）及 [`../lean_spec/`](../lean_spec/AGENTS.md)（`Lean-SPEC` 形式化规格目录）平级并列。

本目录直接平铺存放全部 11 个 `.lean` 模块（无多余嵌套子目录），严格按照 `PPTV2L` 自顶向下框架链条构建：
1. 顶层统一由第 4 层 **`Module InPorts OutPorts`** 实例化（支持 `Module.instantiate` 层次化子模块例化与调用 `assign` 的 `portWire` 端口适配）；
2. 所有输入输出端口及内部节点均使用第 2 层原名信号类型（**`wire`**、**`uwire`**、**`reg`**）；
3. 组合逻辑与时序逻辑均显式调用第 3 层原语（**`assign`**、**`always_star`**、**`always_posedge`**、**`always_posedge_rst`**、`vfor`、`generateFold`、`generateIf`）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 模块清单（全部零 `sorry`）

| 序号 | `Lean-RTL` 文件 | 对照 Verilog RTL | 自顶向下框架调用要点 | 已证纯端口跨周期黑盒定理 / 仿真互锁 |
| :---: | :--- | :--- | :--- | :--- |
| 1 | [`SyncReset.lean`](./SyncReset.lean) | [`sync_reset.v`](../rtl/sync_reset.v) | `Module` → `always_posedge_rst` + `reg N` + `assign` + `wire 1` | `sync_reset_mod_async_assert`、`sync_reset_mod_release_spec` |
| 2 | [`ServAligner.lean`](./ServAligner.lean) | [`serv_aligner.v`](../rtl/serv_aligner.v) | `Module` → 双独立 `always_posedge`（`reg 16`, `reg 1`）+ 6 条 `assign` `wire` | `serv_aligner_mod_aligned_temporal_spec`、`serv_aligner_mod_misaligned_temporal_spec`（3 拍跨字重组） |
| 3 | [`ServAlu.lean`](./ServAlu.lean) | [`serv_alu.v`](../rtl/serv_alu.v) | `Module` → `always_posedge` + 多路 `assign` `wire W` + `repBit` + `add3Ctx` | `serv_alu_mod_w4_bool_spec`、`serv_alu_mod_w4_two_cycle_cmp_spec`（预装借位跨拍比较 `==`/`ult`/`slt`） |
| 4 | [`PriorityEncoder.lean`](./PriorityEncoder.lean) | [`priority_encoder.v`](../rtl/priority_encoder.v) | `Module` → `UnpackedArray LEVELS (wire HALF_W)` + `generateFold` + `assign` | `priority_encoder_mod_w8_msb_spec`、`priority_encoder_mod_w8_lsb_spec` |
| 5 | [`ServBufreg.lean`](./ServBufreg.lean) | [`serv_bufreg.v`](../rtl/serv_bufreg.v) | **单一参数化 `Module`** 封装 `W=1` 与 `W=4` 生成分支局部 `reg`（`lsb`, `data_tail`）与 `+:` `assign` | `serv_bufreg_mod_word_aligned_spec`、`serv_bufreg_mod_w4_shift_and_tap_spec` |
| 6 | [`AxisFrameLen.lean`](./AxisFrameLen.lean) | [`axis_frame_len.v`](../rtl/axis_frame_len.v) | `Module` → `always_star`（含 `vfor` `integer`）+ `always_posedge` + `assign` | `axis_frame_len_mod_two_beat_frame_temporal_spec`（4 拍完整帧计数与自动归零） |
| 7 | [`UartTx.lean`](./UartTx.lean) | [`uart_tx.v`](../rtl/uart_tx.v) | `Module` → `always_posedge`（6 路带初值 `reg`）+ 3 条 `assign` `wire` | `uart_tx_mod_reset_handshake_start_temporal_spec` |
| 8 | [`UartRx.lean`](./UartRx.lean) | [`uart_rx.v`](../rtl/uart_rx.v) | `Module` → `always_posedge`（9 路带初值 `reg`）+ 5 条 `assign` `wire` | `uart_rx_mod_reset_and_start_detect_temporal_spec` |
| 9 | [`AxisCrosspoint.lean`](./AxisCrosspoint.lean) | [`axis_crosspoint.v`](../rtl/axis_crosspoint.v) | `Module` → `always_posedge`（`vfor 4` 动态 `+:` 15 路 `reg`）+ 7 条 `assign` | `axis_crosspoint_mod_two_cycle_pipeline_spec`（任意拍 `t ↦ t+2` 4×4 全通道精确路由） |
| 10 | [`ServCsr.lean`](./ServCsr.lean) | [`serv_csr.v`](../rtl/serv_csr.v) | `Module` → 区分 `output reg o_new_irq` 与 `output wire o_csr_in, o_q` + `always_posedge` + `assign` | `serv_csr_mod_w4_alu_spec`、`serv_csr_mod_blackbox_trap_mret_roundtrip_spec`（4 拍纯引脚写 MIE→Trap→MRET→读回验证） |
| 11 | [`UartLoopback.lean`](./UartLoopback.lean) | 跨模块嵌套集成 (`uart_tx` + `uart_rx`) | 顶层父 `Module` 通过 `Module.instantiate` 与 `portWire` 嵌套互连 `u_tx` 与 `u_rx` | 编译期 `#guard` 验证跨 93 个时钟周期的 8N1 字节 `0xA5` 串行线网收发闭环 |
