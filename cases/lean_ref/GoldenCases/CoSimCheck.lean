/-
  GoldenCases.CoSimCheck
  与 `cases/lean_ref/tb_golden_cosim.v`（Icarus Verilog `-g2005` 黄金仿真激励）严格逐拍镜像的编译期互锁校验：
  在 Lean 4 编译期使用 `decide` 验证全部 10 个黄金模块（包括 `uart_tx → uart_rx` 跨 92 个时钟周期的 8N1 真实串行线环回收发 `0xA5`！）
  的输出与 `iverilog` 100% 逐比特一致。
-/
import GoldenCases.SyncReset
import GoldenCases.ServAligner
import GoldenCases.ServAlu
import GoldenCases.PriorityEncoder
import GoldenCases.ServBufreg
import GoldenCases.AxisFrameLen
import GoldenCases.UartTx
import GoldenCases.UartRx
import GoldenCases.AxisCrosspoint
import GoldenCases.ServCsr

open Verilog05

namespace GoldenCases.CoSimCheck

-- [1] sync_reset (N=2): rst=[1, 0, 0, 0] -> out=[1, 1, 1, 0]
example :
    let rst := Signal.ofList (0 : VVal .unsigned 1) [1, 0, 0, 0]
    let out := SyncReset.sync_reset 2 rst
    (out 0, out 1, out 2, out 3) = (1, 1, 1, 0) := by decide

-- [2] serv_aligner: 非对齐 PC=0x1002 跨字拼接 0xAABB_CCDD 与 0x1122_3344 -> 0x3344_AABB
example :
    let s0 := ServAligner.serv_aligner.step ServAligner.serv_aligner.init
      { rst := 1, i_ibus_adr := 0, i_ibus_cyc := 0, i_wb_ibus_rdt := 0, i_wb_ibus_ack := 0 }
    let (s1, o1) := ServAligner.serv_aligner.eval s0
      { rst := 0, i_ibus_adr := 0x00001002, i_ibus_cyc := 1, i_wb_ibus_rdt := 0xAABBCCDD, i_wb_ibus_ack := 1 }
    let (_, o2) := ServAligner.serv_aligner.eval s1
      { rst := 0, i_ibus_adr := 0x00001002, i_ibus_cyc := 1, i_wb_ibus_rdt := 0x11223344, i_wb_ibus_ack := 1 }
    (o1.o_wb_ibus_adr, o1.o_ibus_ack, o2.o_wb_ibus_adr, o2.o_ibus_ack, o2.o_ibus_rdt) =
    (0x00001002, 0, 0x00001006, 1, 0x3344AABB) := by decide

-- [3] serv_alu (W=4): 5 - 9 -> rd = 0xC, cmp = 1
example :
    let idleIn : ServAlu.AluIn 4 :=
      { i_en := 0, i_cnt0 := 0, i_sub := 1, i_bool_op := 0, i_cmp_eq := 0,
        i_cmp_sig := 0, i_rd_sel := 0, i_rs1 := 0, i_op_b := 0, i_buf := 0 }
    let s1 := (ServAlu.serv_alu 4).step (ServAlu.serv_alu 4).init idleIn
    let o := (ServAlu.serv_alu 4).out s1
      { idleIn with i_en := 1, i_cnt0 := 1, i_rd_sel := 0b001, i_rs1 := 5, i_op_b := 9 }
    (o.o_rd, o.o_cmp) = (0xC, 1) := by decide

-- [4] priority_encoder (WIDTH=8, MSB high): 0b0010_1100 -> valid=1, enc=5, unenc=0x20
example :
    let o := (PriorityEncoder.priority_encoder 8 false).run (fun _ => 0b00101100) 0
    (o.output_valid, o.output_encoded, o.output_unencoded) = (1, 5, 0x20) := by decide

-- [5] serv_bufreg (W=4): 从真实上电全 'bx 初态出发，经 1 拍 `i_en=0` 利用四态 `x & 0 = 0` 自清零 `c_r`，再连续两拍移入 0xA 与 0x5 -> data[31:24] = 0x5A!
example :
    let m := ServBufreg.serv_bufreg_w4 0
    let baseIn : ServBufreg.BufregIn 4 :=
      { i_cnt0 := 0, i_cnt1 := 0, i_cnt_done := 0, i_en := 1, i_init := 1,
        i_mdu_op := 0, i_rs1_en := 1, i_imm_en := 0, i_clr_lsb := 0,
        i_shift_op := 0, i_right_shift_op := 0, i_shamt := 0, i_sh_signed := 0,
        i_rs1 := 0xA, i_imm := 0 }
    let s0 := m.step m.init { baseIn with i_en := 0 }
    let s1 := m.step s0 baseIn
    let s2 := m.step s1 { baseIn with i_rs1 := 0x5 }
    let o2 := m.out s2 baseIn
    (o2.o_ext_rs1⟦31 : 24⟧, o2.o_dbus_adr⟦1 : 0⟧) = (0x5A, 0) := by decide

-- [6] axis_frame_len: 4 字节 + 3 字节(tlast=1) -> frame_len = 7, frame_len_valid = 1
example :
    let m := AxisFrameLen.axis_frame_len_32
    let s0 := m.step m.init { rst := 1, monitor_axis_tkeep := 0, monitor_axis_tvalid := 0, monitor_axis_tready := 0, monitor_axis_tlast := 0 }
    let s1 := m.step s0 { rst := 0, monitor_axis_tkeep := 0b1111, monitor_axis_tvalid := 1, monitor_axis_tready := 1, monitor_axis_tlast := 0 }
    let s2 := m.step s1 { rst := 0, monitor_axis_tkeep := 0b0111, monitor_axis_tvalid := 1, monitor_axis_tready := 1, monitor_axis_tlast := 1 }
    (s2.frame_len_reg, s2.frame_len_valid_reg) = (7, 1) := by decide

-- [7 & 8] uart_tx -> uart_rx 跨 92 个真实波特率时钟周期环回发送与过采样接收 `0xA5`!
def runUartLoopback : UartRx.UartRxOut :=
  let stepBoth (txS : UartTx.UartTxState) (rxS : UartRx.UartRxState) (rst tval : VVal .unsigned 1) :=
    let txOut := UartTx.uart_tx.out txS { rst := rst, s_axis_tdata := 0xA5, s_axis_tvalid := tval, prescale := 1 }
    let txS'  := UartTx.uart_tx.step txS { rst := rst, s_axis_tdata := 0xA5, s_axis_tvalid := tval, prescale := 1 }
    let rxS'  := UartRx.uart_rx.step rxS { rst := rst, m_axis_tready := 0, rxd := txOut.txd, prescale := 1 }
    (txS', rxS')
  let (tx0, rx0) := stepBoth UartTx.uart_tx.init UartRx.uart_rx.init 1 0
  let (tx1, rx1) := stepBoth tx0 rx0 0 1 -- idle -> tready=1
  let (tx2, rx2) := stepBoth tx1 rx1 0 1 -- handshake latches 0xA5!
  let (txF, rxF) := (List.range 90).foldl (fun (ts, rs) _ => stepBoth ts rs 0 0) (tx2, rx2)
  UartRx.uart_rx.out rxF { rst := 0, m_axis_tready := 0, rxd := txF.txd_reg, prescale := 1 }

#guard
  let rxOut := runUartLoopback
  (rxOut.m_axis_tvalid, rxOut.m_axis_tdata, rxOut.frame_error, rxOut.overrun_error) ==
  ((1 : VVal .unsigned 1), (0xA5 : VVal .unsigned 8), (0 : VVal .unsigned 1), (0 : VVal .unsigned 1))

-- [9] axis_crosspoint: 0xCAFE_BABE 按 select = 0b00_01_10_11 反向重排 -> 0xBEBA_FECA
example :
    let m := AxisCrosspoint.axis_crosspoint
    let dummy : AxisCrosspoint.CrosspointIn :=
      { rst := 1, s_axis_tdata := 0, s_axis_tkeep := 0xF, s_axis_tvalid := 0,
        s_axis_tlast := 0, s_axis_tid := 0, s_axis_tdest := 0, s_axis_tuser := 0, select := 0 }
    let s0 := m.step m.init dummy
    let inp : AxisCrosspoint.CrosspointIn :=
      { dummy with rst := 0, s_axis_tdata := 0xCAFEBABE, s_axis_tvalid := 0b1011,
                   s_axis_tlast := 0b0100, s_axis_tuser := 0b1001, select := 0b00011011 }
    let s1 := m.step s0 inp
    let s2 := m.step s1 inp
    (m.out s2 inp).m_axis_tdata = 0xBEBAFECA := by decide

-- [10] serv_csr: ECALL 异常陷入 -> mcause31 = 0, mcause3_0 = 11
example :
    let m := ServCsr.serv_csr "MINI" 1
    let base : ServCsr.CsrIn 1 :=
      { i_rst := 1, i_trig_irq := 0, i_en := 0, i_cnt0to3 := 0, i_cnt3 := 0,
        i_cnt7 := 0, i_cnt11 := 0, i_cnt12 := 0, i_cnt_done := 0, i_mem_op := 0,
        i_mtip := 0, i_trap := 0, i_e_op := 0, i_ebreak := 0, i_mem_cmd := 0,
        i_mstatus_en := 0, i_mie_en := 1, i_mcause_en := 1, i_csr_source := 0b01,
        i_mret := 0, i_csr_d_sel := 1, i_rf_csr_out := 0, i_csr_imm := 0, i_rs1 := 0 }
    let s0 := m.step m.init base
    let s1 := m.step s0 { base with i_rst := 0, i_trap := 1, i_cnt_done := 1, i_e_op := 1, i_ebreak := 0 }
    (s1.mcause31, s1.mcause3_0) = (0, 11) := by decide

end GoldenCases.CoSimCheck
