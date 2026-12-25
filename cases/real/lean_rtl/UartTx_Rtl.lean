/-
  UartTx_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/uart_tx.v`：参数化 AXI4-Stream UART 发送器。
-/
import UartTx_Ports

open Verilog05

namespace UartTx

structure UartTxState (DATA_WIDTH : parameter := 8) where
  s_axis_tready_reg : VVal .unsigned 1
  txd_reg           : VVal .unsigned 1
  busy_reg          : VVal .unsigned 1
  data_reg          : VVal .unsigned (1 + DATA_WIDTH)
  prescale_reg      : VVal .unsigned 19
  bit_cnt           : VVal .unsigned 4
  deriving DecidableEq, Repr

instance {dw : Nat} : MuxMergeable (UartTxState dw) where
  mux4 c t f :=
    { s_axis_tready_reg := MuxMergeable.mux4 c t.s_axis_tready_reg f.s_axis_tready_reg
      txd_reg           := MuxMergeable.mux4 c t.txd_reg           f.txd_reg
      busy_reg          := MuxMergeable.mux4 c t.busy_reg          f.busy_reg
      data_reg          := MuxMergeable.mux4 c t.data_reg          f.data_reg
      prescale_reg      := MuxMergeable.mux4 c t.prescale_reg      f.prescale_reg
      bit_cnt           := MuxMergeable.mux4 c t.bit_cnt           f.bit_cnt }
  bmux c t f :=
    { s_axis_tready_reg := MuxMergeable.bmux c t.s_axis_tready_reg f.s_axis_tready_reg
      txd_reg           := MuxMergeable.bmux c t.txd_reg           f.txd_reg
      busy_reg          := MuxMergeable.bmux c t.busy_reg          f.busy_reg
      data_reg          := MuxMergeable.bmux c t.data_reg          f.data_reg
      prescale_reg      := MuxMergeable.bmux c t.prescale_reg      f.prescale_reg
      bit_cnt           := MuxMergeable.bmux c t.bit_cnt           f.bit_cnt }

instance {dw : Nat} : HasInitX (UartTxState dw) where
  initX :=
    { s_axis_tready_reg := HasInitX.initX
      txd_reg           := HasInitX.initX
      busy_reg          := HasInitX.initX
      data_reg          := HasInitX.initX
      prescale_reg      := HasInitX.initX
      bit_cnt           := HasInitX.initX }

@[simp] def uartTxDeclInit (dw : Nat) : UartTxState dw :=
  { s_axis_tready_reg := 0, txd_reg := 1, busy_reg := 0,
    data_reg := 0, prescale_reg := 0, bit_cnt := 0 }

@[simp] def uartTxSeqNext (p : Params) (inp : InputPorts p) (t : Nat)
    (s : UartTxState p.DATA_WIDTH) : UartTxState p.DATA_WIDTH :=
  let prescale_x8 : VVal .unsigned 19 :=
    (VVal.assignTo 19 .unsigned (inp.prescale t)) <<ᵥ (3 : VVal .unsigned 4)
  let st_rst : UartTxState p.DATA_WIDTH :=
    { s with s_axis_tready_reg := 0, txd_reg := 1, prescale_reg := 0, bit_cnt := 0, busy_reg := 0 }
  let st_wait : UartTxState p.DATA_WIDTH :=
    { s with s_axis_tready_reg := 0, prescale_reg := s.prescale_reg - 1 }
  let st_idle_no_val : UartTxState p.DATA_WIDTH :=
    { s with s_axis_tready_reg := 1, busy_reg := 0 }
  let st_idle_start : UartTxState p.DATA_WIDTH :=
    { s with
      s_axis_tready_reg := !ᵥ s.s_axis_tready_reg
      prescale_reg      := prescale_x8 - 1
      bit_cnt           := OfNat.ofNat (p.DATA_WIDTH + 1)
      data_reg          := (1 : VVal .unsigned 1) ++ (inp.s_axis_tdata t)
      txd_reg           := 0
      busy_reg          := 1 }
  let st_idle : UartTxState p.DATA_WIDTH := vif (inp.s_axis_tvalid t) st_idle_start st_idle_no_val
  let concat_shift : VVal .unsigned ((1 + p.DATA_WIDTH) + 1) :=
    VVal.assignTo ((1 + p.DATA_WIDTH) + 1) .unsigned ((0 : VVal .unsigned 1) ++ s.data_reg)
  let (shifted_data, shifted_txd) := VVal.splitHiLo (1 + p.DATA_WIDTH) 1 concat_shift
  let st_shift : UartTxState p.DATA_WIDTH :=
    { s with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8 - 1, data_reg := shifted_data, txd_reg := shifted_txd }
  let st_stop : UartTxState p.DATA_WIDTH :=
    { s with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8, txd_reg := 1 }
  let st_active : UartTxState p.DATA_WIDTH :=
    vif (s.bit_cnt >ᵥ (1 : VVal .unsigned 4)) st_shift
      (vif (s.bit_cnt ==ᵥ (1 : VVal .unsigned 4)) st_stop s)
  let st_run : UartTxState p.DATA_WIDTH :=
    vif (s.prescale_reg >ᵥ (0 : VVal .unsigned 19)) st_wait
      (vif (s.bit_cnt ==ᵥ (0 : VVal .unsigned 4)) st_idle st_active)
  vif (inp.rst t) st_rst st_run

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let seq_regs : Signal (UartTxState p.DATA_WIDTH) :=
      always_posedge (uartTxSeqNext p inp) (uartTxDeclInit p.DATA_WIDTH)

    let s_axis_tready_reg : reg 1 := fun t => (seq_regs t).s_axis_tready_reg
    let txd_reg           : reg 1 := fun t => (seq_regs t).txd_reg
    let busy_reg          : reg 1 := fun t => (seq_regs t).busy_reg

    let s_axis_tready : wire 1 := assign s_axis_tready_reg
    let txd           : wire 1 := assign txd_reg
    let busy          : wire 1 := assign busy_reg
    { s_axis_tready, txd, busy }

end UartTx
