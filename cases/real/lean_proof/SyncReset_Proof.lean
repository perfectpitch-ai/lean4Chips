/-
  SyncReset_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import SyncReset_Rtl
import SyncReset_Spec

open Verilog05

namespace SyncReset

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{ rst := Signal.const 0 }, trivial⟩
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  cases p with
  | mk N =>
    dsimp [valid_params] at hp
    subst hp
    intro inp _
    constructor
    · intro t h_rst
      cases t with
      | zero =>
        simp only [rtl, assign, always_posedge_rst_zero, h_rst]
        v05_decide
      | succ k =>
        simp only [rtl, assign, always_posedge_rst_succ, h_rst]
        v05_decide
    · intro t h0 h1 h2 h3
      cases t with
      | zero =>
        simp only [rtl, assign, always_posedge_rst_succ, always_posedge_rst_zero, h0, h1, h2, h3]
        v05_decide
      | succ k =>
        simp only [rtl, assign, always_posedge_rst_succ, h0, h1, h2, h3]
        v05_decide
  -- [PROOF_END]

end SyncReset
