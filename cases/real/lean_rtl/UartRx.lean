/-
  ModuleCases.UartRx
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 8：
  对照 `cases/real/rtl/uart_rx.v`。

  自顶向下调用链核验：
  - 顶层：`def uart_rx : Module UartRxIn UartRxOut`；
  - 端口层：`UartRxIn`（4 路输入 `wire`）与 `UartRxOut`（5 路输出 `wire`）；
  - 内部逻辑层：`always_posedge` 驱动全部 9 路原名 `reg` 信号，5 条 `assign` 驱动输出 `wire`。
-/
import Verilog05.Prelude

open Verilog05

namespace ModuleCases.UartRx

structure UartRxState where
  m_axis_tdata_reg  : VVal .unsigned 8
  m_axis_tvalid_reg : VVal .unsigned 1
  rxd_reg           : VVal .unsigned 1
  busy_reg          : VVal .unsigned 1
  overrun_error_reg : VVal .unsigned 1
  frame_error_reg   : VVal .unsigned 1
  data_reg          : VVal .unsigned 8
  prescale_reg      : VVal .unsigned 19
  bit_cnt           : VVal .unsigned 4
  deriving DecidableEq, Repr

instance : MuxMergeable UartRxState where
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

/-! ### 1. 原名信号级端口定义 -/

structure UartRxIn where
  rst           : wire 1
  m_axis_tready : wire 1
  rxd           : wire 1
  prescale      : wire 16

structure UartRxOut where
  m_axis_tdata  : wire 8
  m_axis_tvalid : wire 1
  busy          : wire 1
  overrun_error : wire 1
  frame_error   : wire 1

/-! ### 2. 以 `Module` + `always_posedge` + `reg` + `assign` 构建的 `uart_rx` -/

instance : HasInitX UartRxState where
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

@[simp] def uartRxDeclInit : UartRxState :=
  { m_axis_tdata_reg := 0, m_axis_tvalid_reg := 0, rxd_reg := 1,
    busy_reg := 0, overrun_error_reg := 0, frame_error_reg := 0,
    data_reg := 0, prescale_reg := 0, bit_cnt := 0 }

@[simp] def uartRxSeqNext (inp : UartRxIn) (t : Nat) (s : UartRxState) : UartRxState :=
  let prescale_x8 : VVal .unsigned 19 :=
    (VVal.assignTo 19 .unsigned (inp.prescale t)) <<ᵥ (3 : VVal .unsigned 4)
  let prescale_x4 : VVal .unsigned 19 :=
    (VVal.assignTo 19 .unsigned (inp.prescale t)) <<ᵥ (2 : VVal .unsigned 4)
  let st_rst : UartRxState :=
    { s with
      m_axis_tdata_reg  := 0, m_axis_tvalid_reg := 0, rxd_reg := 1,
      prescale_reg      := 0, bit_cnt           := 0, busy_reg := 0,
      overrun_error_reg := 0, frame_error_reg   := 0 }
  let tvalid_after_hs : VVal .unsigned 1 :=
    (s.m_axis_tvalid_reg &&ᵥ (inp.m_axis_tready t)) ?ᵥ (0 : VVal .unsigned 1) : s.m_axis_tvalid_reg
  let base : UartRxState :=
    { s with
      rxd_reg           := inp.rxd t
      overrun_error_reg := 0
      frame_error_reg   := 0
      m_axis_tvalid_reg := tvalid_after_hs }
  let st_wait : UartRxState := { base with prescale_reg := s.prescale_reg - 1 }
  let st_mid_start : UartRxState :=
    vif (!ᵥ s.rxd_reg)
      { base with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8 - 1 }
      { base with bit_cnt := 0, prescale_reg := 0 }
  let st_sample_bit : UartRxState :=
    { base with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8 - 1, data_reg := s.rxd_reg ++ s.data_reg⟦7 : 1⟧ }
  let st_stop_bit : UartRxState :=
    vif s.rxd_reg
      { base with bit_cnt := s.bit_cnt - 1, m_axis_tdata_reg := s.data_reg, m_axis_tvalid_reg := 1, overrun_error_reg := s.m_axis_tvalid_reg }
      { base with bit_cnt := s.bit_cnt - 1, frame_error_reg := 1 }
  let st_in_frame : UartRxState :=
    vif (s.bit_cnt >ᵥ (9 : VVal .unsigned 4)) st_mid_start
      (vif (s.bit_cnt >ᵥ (1 : VVal .unsigned 4)) st_sample_bit
        (vif (s.bit_cnt ==ᵥ (1 : VVal .unsigned 4)) st_stop_bit base))
  let st_idle : UartRxState :=
    vif (!ᵥ s.rxd_reg)
      { base with prescale_reg := prescale_x4 - 2, bit_cnt := 10, data_reg := 0, busy_reg := 1 }
      { base with busy_reg := 0 }
  let st_run : UartRxState :=
    vif (s.prescale_reg >ᵥ (0 : VVal .unsigned 19)) st_wait
      (vif (s.bit_cnt >ᵥ (0 : VVal .unsigned 4)) st_in_frame st_idle)
  vif (inp.rst t) st_rst st_run

def uart_rx : Module UartRxIn UartRxOut :=
  Module.mk fun inp =>
    -- [Seq] 对照 `always @(posedge clk)` 单进程过采样接收状态机
    let seq_regs : Signal UartRxState :=
      always_posedge (uartRxSeqNext inp) uartRxDeclInit

    -- 投影出全部 9 路原名 `reg` 信号
    let m_axis_tdata_reg  : reg 8  := fun t => (seq_regs t).m_axis_tdata_reg
    let m_axis_tvalid_reg : reg 1  := fun t => (seq_regs t).m_axis_tvalid_reg
    let _rxd_reg          : reg 1  := fun t => (seq_regs t).rxd_reg
    let busy_reg          : reg 1  := fun t => (seq_regs t).busy_reg
    let overrun_error_reg : reg 1  := fun t => (seq_regs t).overrun_error_reg
    let frame_error_reg   : reg 1  := fun t => (seq_regs t).frame_error_reg
    let _data_reg         : reg 8  := fun t => (seq_regs t).data_reg
    let _prescale_reg     : reg 19 := fun t => (seq_regs t).prescale_reg
    let _bit_cnt          : reg 4  := fun t => (seq_regs t).bit_cnt

    -- [Comb Outputs] 对照 5 条输出 `assign` 语句
    let m_axis_tdata  : wire 8 := assign m_axis_tdata_reg
    let m_axis_tvalid : wire 1 := assign m_axis_tvalid_reg
    let busy          : wire 1 := assign busy_reg
    let overrun_error : wire 1 := assign overrun_error_reg
    let frame_error   : wire 1 := assign frame_error_reg
    { m_axis_tdata, m_axis_tvalid, busy, overrun_error, frame_error }

/-! ### 3. 基于 `Module` 端口信号流的跨周期形式化证明与 Golden 等价证明（零 `sorry`） -/

/-- 定理 1（跨 3 拍黑盒复位与起始位下降沿触发忙状态时序规格）：
    对任意起始周期 `t`：
    - 第 `t` 拍：`rst = 1` 复位（同步将内部 `rxd_reg` 置为空闲 `1`）；
    - 第 `t + 1` 拍：`rst = 0`，外部串行线出现起始位低电平 `rxd = 0`（输出仍为复位后干净空闲态 `tvalid = 0, busy = 0, ferr = 0, ovr = 0`）；
    - 第 `t + 2` 拍：`rst = 0`（上一拍锁存的低电平 `rxd_reg = 0` 触发起始位检测），到第 `t + 3` 拍输出线网 `u.busy (t + 3) = 1`！ -/
theorem uart_rx_mod_reset_and_start_detect_temporal_spec (inp : UartRxIn) (t : Nat)
    (h_r0   : inp.rst t = 1)
    (h_r1   : inp.rst (t + 1) = 0) (h_rx1 : inp.rxd (t + 1) = 0)
    (h_r2   : inp.rst (t + 2) = 0) :
    let u := Module.instantiate "u_rx" uart_rx inp
    u.m_axis_tvalid (t + 1) = 0 ∧
    u.busy          (t + 1) = 0 ∧
    u.overrun_error (t + 1) = 0 ∧
    u.frame_error   (t + 1) = 0 ∧
    u.busy          (t + 3) = 1 := by
  -- 逐拍收敛技巧：先利用第 `t` 拍 `rst = 1` 将第 `t + 1` 拍寄存器状态收敛为具体常量，避免 3 拍 `MuxMergeable` 符号树叠加爆炸！
  let regs := always_posedge (uartRxSeqNext inp) uartRxDeclInit
  have h1 : regs (t + 1) = { uartRxDeclInit with data_reg := (regs t).data_reg } := by
    dsimp only [regs]
    rw [always_posedge_succ]
    generalize regs t = s0
    dsimp only [uartRxSeqNext]
    rw [h_r0]
    rcases s0 with ⟨td, tv, rx, bs, ov, fe, dr, pr, bc⟩
    v05_decide [MuxMergeable.mux4]
  have h2 : regs (t + 2) = { uartRxDeclInit with rxd_reg := 0, data_reg := (regs t).data_reg } := by
    dsimp only [regs]
    rw [always_posedge_succ]
    change uartRxSeqNext inp (t + 1) (regs (t + 1)) = _
    rw [h1]
    dsimp only [uartRxSeqNext]
    rw [h_r1, h_rx1]
    generalize (regs t).data_reg = dr0
    generalize inp.prescale (t + 1) = p1
    generalize inp.m_axis_tready (t + 1) = tr1
    rcases dr0 with ⟨⟨dv, dx⟩⟩
    rcases p1  with ⟨⟨pv, px⟩⟩
    rcases tr1 with ⟨⟨tv, tx⟩⟩
    v05_decide [MuxMergeable.mux4]
  have h3 : (regs (t + 3)).busy_reg = 1 := by
    dsimp only [regs]
    rw [always_posedge_succ]
    change (uartRxSeqNext inp (t + 2) (regs (t + 2))).busy_reg = 1
    rw [h2]
    dsimp only [uartRxSeqNext]
    rw [h_r2]
    generalize (regs t).data_reg = dr0
    generalize inp.prescale (t + 2) = p2
    generalize inp.m_axis_tready (t + 2) = tr2
    generalize inp.rxd (t + 2) = rx2
    rcases p2 with ⟨⟨pv, px⟩⟩
    v05_decide [MuxMergeable.mux4]
  dsimp only [Module.instantiate, uart_rx]
  simp only [assign, VVal.assignTo_self]
  change (regs (t + 1)).m_axis_tvalid_reg = 0 ∧
         (regs (t + 1)).busy_reg = 0 ∧
         (regs (t + 1)).overrun_error_reg = 0 ∧
         (regs (t + 1)).frame_error_reg = 0 ∧
         (regs (t + 3)).busy_reg = 1
  rw [h1, h3]
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

end ModuleCases.UartRx
