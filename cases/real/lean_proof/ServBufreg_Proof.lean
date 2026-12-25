/-
  ServBufreg_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import ServBufreg_Rtl
import ServBufreg_Spec

open Verilog05

namespace ServBufreg

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{
    i_cnt0 := Signal.const 0, i_cnt1 := Signal.const 0, i_cnt_done := Signal.const 0,
    i_en := Signal.const 0, i_init := Signal.const 0, i_mdu_op := Signal.const 0,
    i_rs1_en := Signal.const 0, i_imm_en := Signal.const 0, i_clr_lsb := Signal.const 0,
    i_shift_op := Signal.const 0, i_right_shift_op := Signal.const 0,
    i_shamt := Signal.const 0, i_sh_signed := Signal.const 0,
    i_rs1 := Signal.const 0, i_imm := Signal.const 0
  }, trivial⟩
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  cases p with
  | mk mdu W =>
    dsimp [valid_params] at hp
    rcases hp with rfl | rfl
    · -- 分支 1：W = 1
      intro inp _
      constructor
      · intro t
        simp only [rtl, ↓reduceDIte, assign]
        generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 32) = d1_t
        rcases d1_t with ⟨⟨d1v, d1x⟩⟩
        v05_decide
      · intro h4; cases h4
    · -- 分支 2：W = 4
      intro inp _
      constructor
      · intro t
        simp only [rtl, ↓reduceDIte, Nat.reduceEqDiff, assign]
        generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3) = st4_t
        rcases st4_t with ⟨⟨⟨d4v, d4x⟩⟩, _, _⟩
        v05_decide
      · intro h4 t h_en h_init h_sh2 h_ss2
        have h4_rfl : h4 = rfl := Subsingleton.elim _ _
        subst h4_rfl
        dsimp only [rtl]
        simp only [↓reduceDIte, Nat.reduceEqDiff, assign, always_posedge_succ, bufregW4Next, VVal.castWidth]
        rw [h_en, h_init]
        generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3) = st4_t
        generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 4) = cr_t
        revert h_sh2 h_ss2
        generalize inp.i_shamt t          = shamt_t
        generalize inp.i_sh_signed t      = ssig_t
        generalize inp.i_shift_op t       = sop_t
        generalize inp.i_right_shift_op t = rsop_t
        rcases st4_t   with ⟨⟨⟨dv, dx⟩⟩, ⟨⟨lv, lx⟩⟩, ⟨⟨tv, tx⟩⟩⟩
        rcases shamt_t with ⟨⟨shv, shx⟩⟩
        rcases ssig_t  with ⟨⟨ssv, ssx⟩⟩
        intro h_sh2 h_ss2
        constructor
        · intro hd2; v05_decide
        · intro hd2 hsop hrsop; subst hsop; subst hrsop; v05_decide
  -- [PROOF_END]

end ServBufreg
