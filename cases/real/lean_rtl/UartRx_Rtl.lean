/-
  UartRx_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/uart_rx.v`：参数化 AXI4-Stream UART 接收器。
-/
import UartRx_Ports

open Verilog05

namespace UartRx

structure UartRxState (DATA_WIDTH : parameter := 8) where
  m_axis_tdata_reg  : VVal .unsigned DATA_WIDTH
  m_axis_tvalid_reg : VVal .unsigned 1
  rxd_reg           : VVal .unsigned 1
  busy_reg          : VVal .unsigned 1
  overrun_error_reg : VVal .unsigned 1
  frame_error_reg   : VVal .unsigned 1
  data_reg          : VVal .unsigned DATA_WIDTH
  prescale_reg      : VVal .unsigned 19
  bit_cnt           : VVal .unsigned 4
  deriving DecidableEq, Repr

instance {dw : Nat} : MuxMergeable (UartRxState dw) where
  mux4 c t f :=
    { m_axis_tdata_reg  := MuxMergeable.mux4 c t.m_axis_tdata_reg  f.m_axis_tdata_reg
      m_axis_tvalid_reg := MuxMergeable.mux4 c t.m_axis_tvalid_reg f.m_axis_tvalid_reg
      rxd_reg           := MuxMergeable.mux4 c t.rxd_reg           f.rxd_reg
      busy_reg          := MuxMergeable.mux4 c t.busy_reg          f.busy_reg
      overrun_error_reg := MuxMergeable.mux4 c t.overrun_error_reg f.overrun_error_reg
      frame_error_reg   := MuxMergeable.mux4 c t.frame_error_reg   f.frame_error_reg
      data_reg          := MuxMergeable.mux4 c t.data_reg          f.data_reg
      prescale_reg      := MuxMergeable.mux4 c t.prescale_reg      f.prescale_reg
      bit_cnt           := MuxMergeable.mux4 c t.bit_cnt           f.bit_cnt }
  bmux c t f :=
    { m_axis_tdata_reg  := MuxMergeable.bmux c t.m_axis_tdata_reg  f.m_axis_tdata_reg
      m_axis_tvalid_reg := MuxMergeable.bmux c t.m_axis_tvalid_reg f.m_axis_tvalid_reg
      rxd_reg           := MuxMergeable.bmux c t.rxd_reg           f.rxd_reg
      busy_reg          := MuxMergeable.bmux c t.busy_reg          f.busy_reg
      overrun_error_reg := MuxMergeable.bmux c t.overrun_error_reg f.overrun_error_reg
      frame_error_reg   := MuxMergeable.bmux c t.frame_error_reg   f.frame_error_reg
      data_reg          := MuxMergeable.bmux c t.data_reg          f.data_reg
      prescale_reg      := MuxMergeable.bmux c t.prescale_reg      f.prescale_reg
      bit_cnt           := MuxMergeable.bmux c t.bit_cnt           f.bit_cnt }

instance {dw : Nat} : HasInitX (UartRxState dw) where
  initX :=
    { m_axis_tdata_reg  := HasInitX.initX
      m_axis_tvalid_reg := HasInitX.initX
      rxd_reg           := HasInitX.initX
      busy_reg          := HasInitX.initX
      overrun_error_reg := HasInitX.initX
      frame_error_reg   := HasInitX.initX
      data_reg          := HasInitX.initX
      prescale_reg      := HasInitX.initX
      bit_cnt           := HasInitX.initX }

@[simp] def uartRxDeclInit (dw : Nat) : UartRxState dw :=
  { m_axis_tdata_reg := 0, m_axis_tvalid_reg := 0, rxd_reg := 1,
    busy_reg := 0, overrun_error_reg := 0, frame_error_reg := 0,
    data_reg := 0, prescale_reg := 0, bit_cnt := 0 }

@[simp] def uartRxSeqNext (p : Params) (inp : InputPorts p) (t : Nat)
    (s : UartRxState p.DATA_WIDTH) : UartRxState p.DATA_WIDTH :=
  let prescale_x8 : VVal .unsigned 19 :=
    (VVal.assignTo 19 .unsigned (inp.prescale t)) <<ᵥ (3 : VVal .unsigned 4)
  let prescale_x4 : VVal .unsigned 19 :=
    (VVal.assignTo 19 .unsigned (inp.prescale t)) <<ᵥ (2 : VVal .unsigned 4)
  let st_rst : UartRxState p.DATA_WIDTH :=
    { s with
      m_axis_tdata_reg  := 0, m_axis_tvalid_reg := 0, rxd_reg := 1,
      prescale_reg      := 0, bit_cnt           := 0, busy_reg := 0,
      overrun_error_reg := 0, frame_error_reg   := 0 }
  let tvalid_after_hs : VVal .unsigned 1 :=
    (s.m_axis_tvalid_reg &&ᵥ (inp.m_axis_tready t)) ?ᵥ (0 : VVal .unsigned 1) : s.m_axis_tvalid_reg
  let base : UartRxState p.DATA_WIDTH :=
    { s with
      rxd_reg           := inp.rxd t
      overrun_error_reg := 0
      frame_error_reg   := 0
      m_axis_tvalid_reg := tvalid_after_hs }
  let st_wait : UartRxState p.DATA_WIDTH := { base with prescale_reg := s.prescale_reg - 1 }
  let st_mid_start : UartRxState p.DATA_WIDTH :=
    vif (!ᵥ s.rxd_reg)
      { base with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8 - 1 }
      { base with bit_cnt := 0, prescale_reg := 0 }
  let shifted_in : VVal .unsigned p.DATA_WIDTH :=
    VVal.assignTo p.DATA_WIDTH .unsigned
      (s.rxd_reg ++ VVal.slice 1 (p.DATA_WIDTH - 1) s.data_reg)
  let st_sample_bit : UartRxState p.DATA_WIDTH :=
    { base with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8 - 1, data_reg := shifted_in }
  let st_stop_bit : UartRxState p.DATA_WIDTH :=
    vif s.rxd_reg
      { base with bit_cnt := s.bit_cnt - 1, m_axis_tdata_reg := s.data_reg, m_axis_tvalid_reg := 1, overrun_error_reg := s.m_axis_tvalid_reg }
      { base with bit_cnt := s.bit_cnt - 1, frame_error_reg := 1 }
  let data_plus1 : VVal .unsigned 4 := OfNat.ofNat (p.DATA_WIDTH + 1)
  let data_plus2 : VVal .unsigned 4 := OfNat.ofNat (p.DATA_WIDTH + 2)
  let st_in_frame : UartRxState p.DATA_WIDTH :=
    vif (s.bit_cnt >ᵥ data_plus1) st_mid_start
      (vif (s.bit_cnt >ᵥ (1 : VVal .unsigned 4)) st_sample_bit
        (vif (s.bit_cnt ==ᵥ (1 : VVal .unsigned 4)) st_stop_bit base))
  let st_idle : UartRxState p.DATA_WIDTH :=
    vif (!ᵥ s.rxd_reg)
      { base with prescale_reg := prescale_x4 - 2, bit_cnt := data_plus2, data_reg := 0, busy_reg := 1 }
      { base with busy_reg := 0 }
  let st_run : UartRxState p.DATA_WIDTH :=
    vif (s.prescale_reg >ᵥ (0 : VVal .unsigned 19)) st_wait
      (vif (s.bit_cnt >ᵥ (0 : VVal .unsigned 4)) st_in_frame st_idle)
  vif (inp.rst t) st_rst st_run

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let seq_regs : Signal (UartRxState p.DATA_WIDTH) :=
      always_posedge (uartRxSeqNext p inp) (uartRxDeclInit p.DATA_WIDTH)

    let m_axis_tdata_reg  : reg p.DATA_WIDTH := fun t => (seq_regs t).m_axis_tdata_reg
    let m_axis_tvalid_reg : reg 1            := fun t => (seq_regs t).m_axis_tvalid_reg
    let busy_reg          : reg 1            := fun t => (seq_regs t).busy_reg
    let overrun_error_reg : reg 1            := fun t => (seq_regs t).overrun_error_reg
    let frame_error_reg   : reg 1            := fun t => (seq_regs t).frame_error_reg

    let m_axis_tdata  : wire p.DATA_WIDTH := assign m_axis_tdata_reg
    let m_axis_tvalid : wire 1            := assign m_axis_tvalid_reg
    let busy          : wire 1            := assign busy_reg
    let overrun_error : wire 1            := assign overrun_error_reg
    let frame_error   : wire 1            := assign frame_error_reg
    { m_axis_tdata, m_axis_tvalid, busy, overrun_error, frame_error }

end UartRx
