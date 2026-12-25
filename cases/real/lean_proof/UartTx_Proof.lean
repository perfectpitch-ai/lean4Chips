/-
  UartTx_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import UartTx_Rtl
import UartTx_Spec

open Verilog05

namespace UartTx

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{
    rst := Signal.const 0
    s_axis_tdata := Signal.const 0
    s_axis_tvalid := Signal.const 0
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
    intro inp _ t h_r0 h_r1 h_v1 h_r2 h_v2
    let regs := always_posedge (uartTxSeqNext { DATA_WIDTH := 8 } inp) (uartTxDeclInit 8)
    have h1 : regs (t + 1) = { uartTxDeclInit 8 with data_reg := (regs t).data_reg } := by
      change uartTxSeqNext { DATA_WIDTH := 8 } inp t (regs t) = _
      generalize regs t = s0
      dsimp only [uartTxSeqNext]
      rw [h_r0]
      generalize inp.prescale t = p0
      generalize inp.s_axis_tdata t = d0
      generalize inp.s_axis_tvalid t = v0
      rcases s0 with ⟨rdy, tx, bs, dr, pr, bc⟩
      v05_decide [MuxMergeable.mux4]
    have h2 : regs (t + 2) = { uartTxDeclInit 8 with s_axis_tready_reg := 1, data_reg := (regs t).data_reg } := by
      dsimp only [regs]
      rw [always_posedge_succ]
      change uartTxSeqNext { DATA_WIDTH := 8 } inp (t + 1) (regs (t + 1)) = _
      rw [h1]
      dsimp only [uartTxSeqNext]
      rw [h_r1, h_v1]
      generalize (regs t).data_reg = dr0
      generalize inp.prescale (t + 1) = p1
      generalize inp.s_axis_tdata (t + 1) = d1
      rcases dr0 with ⟨⟨dv, dx⟩⟩
      rcases p1  with ⟨⟨pv, px⟩⟩
      rcases d1  with ⟨⟨d1v, d1x⟩⟩
      v05_decide [MuxMergeable.mux4]
    have h3 : (regs (t + 3)).txd_reg = 0 ∧ (regs (t + 3)).busy_reg = 1 ∧ (regs (t + 3)).s_axis_tready_reg = 0 := by
      dsimp only [regs]
      rw [always_posedge_succ]
      change (uartTxSeqNext { DATA_WIDTH := 8 } inp (t + 2) (regs (t + 2))).txd_reg = 0 ∧
             (uartTxSeqNext { DATA_WIDTH := 8 } inp (t + 2) (regs (t + 2))).busy_reg = 1 ∧
             (uartTxSeqNext { DATA_WIDTH := 8 } inp (t + 2) (regs (t + 2))).s_axis_tready_reg = 0
      rw [h2]
      dsimp only [uartTxSeqNext]
      rw [h_r2, h_v2]
      generalize (regs t).data_reg = dr0
      generalize inp.prescale (t + 2) = p2
      generalize inp.s_axis_tdata (t + 2) = d2
      rcases p2 with ⟨⟨pv, px⟩⟩
      rcases d2 with ⟨⟨d2v, d2x⟩⟩
      v05_decide [MuxMergeable.mux4]
    dsimp only [rtl]
    simp only [assign, VVal.assignTo_self]
    change (regs (t + 1)).txd_reg = 1 ∧
           (regs (t + 1)).busy_reg = 0 ∧
           (regs (t + 2)).s_axis_tready_reg = 1 ∧
           (regs (t + 2)).txd_reg = 1 ∧
           (regs (t + 3)).txd_reg = 0 ∧
           (regs (t + 3)).busy_reg = 1 ∧
           (regs (t + 3)).s_axis_tready_reg = 0
    rw [h1, h2]
    exact ⟨rfl, rfl, rfl, rfl, h3.1, h3.2.1, h3.2.2⟩
  -- [PROOF_END]

end UartTx
