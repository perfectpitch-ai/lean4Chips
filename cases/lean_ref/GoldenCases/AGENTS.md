# `./cases/lean_ref/GoldenCases/` — 10 个黄金开源 RTL 模块对译与形式化证明清单

本子目录包含 [`../../../cases/verilog/`](../../verilog/AGENTS.md) 全部 10 个开源黄金 Verilog 模块的 Lean 4 高可读对译实现与形式化功能规格等价证明，以及 1 个与 `iverilog` 逐比特互锁的编译期联合仿真校验模块。全部模块在 Lean `4.37.0` 下 **零错误、零警告、零 `sorry`** 编译通过。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 模块与已证核心定理对照表

| 序号 | Lean 4 模块 | 对照开源 Verilog | 核心语法覆盖 | 已形式化证明的核心功能规格定理（零 `sorry`） |
| :---: | :--- | :--- | :--- | :--- |
| 1 | [`SyncReset.lean`](./SyncReset.lean) | [`sync_reset.v`](../../verilog/sync_reset.v) | 参数化深度 `N`、声明初值、`always_posedge_rst` 异步置位同步释放 | `sync_reset_2_async_assert`（任意拍异步立即置位）、`sync_reset_2_release_spec` / `sync_reset_4_release_spec`（`N` 个恢复上升沿精确同步释放） |
| 2 | [`ServAligner.lean`](./ServAligner.lean) | [`serv_aligner.v`](../../verilog/serv_aligner.v) | 未复位 `lower_hw`（`'bx`）+ 同步复位 `ctrl_misal`、32 位跨边界取指重组 | `serv_aligner_aligned_spec`（32 位对齐单拍直通，不受 `lower_hw` `'bx` 干扰）、`serv_aligner_misaligned_two_phase_spec`（16 位非对齐两拍 `pc / pc+4` 跨字拼接与 ACK 门控完整事务证明） |
| 3 | [`ServAlu.lean`](./ServAlu.lean) | [`serv_alu.v`](../../verilog/serv_alu.v) | 参数化切片宽度 `W`、左值拼接进位 `{cy, sum}`、卡诺图布尔运算、1-bit 借位比较链 | `serv_alu_w4_bool_spec`（4 种布尔操作码完备等价）、`serv_alu_w4_add_sub_spec`（5-bit 精确加减进位）、`serv_alu_w4_cmp_all_modes_spec`（`==`、`BitVec.ult`、`BitVec.slt` 三种比较模式完备等价） |
| 4 | [`PriorityEncoder.lean`](./PriorityEncoder.lean) | [`priority_encoder.v`](../../verilog/priority_encoder.v) | `$clog2`、`2**LEVELS`、`UnpackedArray`、多层嵌套 `generate for` 二叉归约树 | `priority_encoder_w4_msb_spec`、`priority_encoder_w4_lsb_spec`、`priority_encoder_w8_msb_spec`、`priority_encoder_w8_lsb_spec`（`WIDTH=4/8` 下 MSB 最高位特征 `(x & u = u) ∧ (x - u < u)` 与 LSB 最低位 `x & (-x)` 完备等价） |
| 5 | [`ServBufreg.lean`](./ServBufreg.lean) | [`serv_bufreg.v`](../../verilog/serv_bufreg.v) | `generate` 分支局部寄存器（`lsb`, `data_tail`）、分裂区间移位、动态 `+:` 抽头 | `serv_bufreg_w1_alignment_spec`（总线字地址低 2 位恒 `00` 与 MDU 掩码）、`serv_bufreg_w1_shift_spec`（双分裂切片更新等价于 32 位逻辑/算术右移）、`serv_bufreg_w4_plus_slice_and_shift_spec`（4-bit 移位与动态 `+:` 子半字节对齐抽头规格） |
| 6 | [`AxisFrameLen.lean`](./AxisFrameLen.lean) | [`axis_frame_len.v`](../../verilog/axis_frame_len.v) | `always @*` + `always @(posedge clk)` 双进程、`integer` 静态 `for` 循环、温度计 `tkeep` | `axis_frame_len_32_beat_count_spec`（5 种温度计掩码字节精确累加与 `tlast` 脉冲）、`axis_frame_len_32_post_report_and_b2b_spec`（次拍自动清零与零气泡背靠背新帧无缝计数） |
| 7 | [`UartTx.lean`](./UartTx.lean) | [`uart_tx.v`](../../verilog/uart_tx.v) | 19-bit 上下文扩展移位 `(prescale << 3) - 1`、同块 NBA 旧值读取 `!tready_reg`、左值拼接移位 | `uart_tx_handshake_start_spec`（握手装帧与起始位）、`uart_tx_prescale_countdown_spec`（分频倒数保持不变式）、`uart_tx_full_8n1_frame_serialization_spec`（11 步端到端 LSB-First `b[0]..b[7]` 串行发射与停止位恢复） |
| 8 | [`UartRx.lean`](./UartRx.lean) | [`uart_rx.v`](../../verilog/uart_rx.v) | 半位宽过采样启动、中点毛刺滤除、右移反串行化、`overrun_error` / `frame_error` | `uart_rx_start_and_glitch_filter_spec`（起始位检测与毛刺拒绝）、`uart_rx_stop_bit_and_error_flags_spec`（停止位发布、溢出与帧错误隔离）、`uart_rx_full_8n1_deserialization_spec`（10 步端到端采样精确还原原始字节 `b`） |
| 9 | [`AxisCrosspoint.lean`](./AxisCrosspoint.lean) | [`axis_crosspoint.v`](../../verilog/axis_crosspoint.v) | 时序块 `for` 循环、嵌套左右端动态 `+:` 读写切片、参数门控边带绑死 | `axis_crosspoint_reset_and_tieoff_spec`（复位清有效位与禁用边带绑死）、`axis_crosspoint_two_stage_full_routing_spec`（4×4 两级流水线全主端口任意路由选择字 100% 精确路由等价） |
| 10 | [`ServCsr.lean`](./ServCsr.lean) | [`serv_csr.v`](../../verilog/serv_csr.v) | 字符串参数 `RESET_STRATEGY`、枚举 `localparam`、显式四态 `{W{1'bx}}`、RISC-V 特权状态机 | `serv_csr_w4_alu_modes_spec`（CSR 全部 4 种读改写模式等价）、`serv_csr_trap_and_mret_spec`（Trap 压栈关中断与 `MRET` 弹栈恢复）、`serv_csr_mcause_isa_table_spec`（Timer IRQ / `EBREAK` / `ECALL` / Load / Store 五类 RISC-V ISA 异常码完备证明） |
| 11 | [`CoSimCheck.lean`](./CoSimCheck.lean) | [`../tb_golden_cosim.v`](../tb_golden_cosim.v) | 全 10 模块编译期 `decide` / `#guard` 联合仿真互锁（含 92 拍 `uart_tx → uart_rx` 环回与 `serv_bufreg` `'bx` 自清零） | 编译期强制校验全部 10 个模型与 `iverilog -g2005` 黄金输出逐比特一致 |
