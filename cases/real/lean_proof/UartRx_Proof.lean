/-
  UartRx_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import UartRx_Rtl
import UartRx_Spec

open Verilog05

namespace UartRx

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{
    rst := Signal.const 0
    m_axis_tready := Signal.const 0
    rxd := Signal.const 1
    prescale := Signal.const 0
  }, trivial⟩
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  cases p with
  | mk dw =>
    dsimp [valid_params] at hp
    subst hp
    intro inp _ t h_r0 h_r1 h_rx1 h_r2
    let regs := always_posedge (uartRxSeqNext { DATA_WIDTH := 8 } inp) (uartRxDeclInit 8)
    have h1 : regs (t + 1) = { uartRxDeclInit 8 with data_reg := (regs t).data_reg } := by
      dsimp only [regs]
      rw [always_posedge_succ]
      generalize regs t = s0
      dsimp only [uartRxSeqNext]
      rw [h_r0]
      rcases s0 with ⟨td, tv, rx, bs, ov, fe, dr, pr, bc⟩
      v05_decide [MuxMergeable.mux4]
    have h2 : regs (t + 2) = { uartRxDeclInit 8 with rxd_reg := 0, data_reg := (regs t).data_reg } := by
      dsimp only [regs]
      rw [always_posedge_succ]
      change uartRxSeqNext { DATA_WIDTH := 8 } inp (t + 1) (regs (t + 1)) = _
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
      change (uartRxSeqNext { DATA_WIDTH := 8 } inp (t + 2) (regs (t + 2))).busy_reg = 1
      rw [h2]
      dsimp only [uartRxSeqNext]
      rw [h_r2]
      generalize (regs t).data_reg = dr0
      generalize inp.prescale (t + 2) = p2
      generalize inp.m_axis_tready (t + 2) = tr2
      generalize inp.rxd (t + 2) = rx2
      rcases p2 with ⟨⟨pv, px⟩⟩
      v05_decide [MuxMergeable.mux4]
    dsimp only [rtl]
    simp only [assign, VVal.assignTo_self]
    change (regs (t + 1)).m_axis_tvalid_reg = 0 ∧
           (regs (t + 1)).busy_reg = 0 ∧
           (regs (t + 1)).overrun_error_reg = 0 ∧
           (regs (t + 1)).frame_error_reg = 0 ∧
           (regs (t + 3)).busy_reg = 1
    rw [h1, h3]
    exact ⟨rfl, rfl, rfl, rfl, rfl⟩
  -- [PROOF_END]

end UartRx
