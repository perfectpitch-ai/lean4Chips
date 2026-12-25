/-
  ServAlu_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import ServAlu_Rtl
import ServAlu_Spec

open Verilog05

namespace ServAlu

private theorem satisfies_for_concrete_w (w : Nat) (hw : w = 1 ∨ w = 4)
    (inp : InputPorts { W := w }) :
    spec { W := w } inp (rtl { W := w } inp) := by
  rcases hw with rfl | rfl
  · -- 分支 1：W = 1
    rcases inp with ⟨i_en, i_cnt0, i_sub, i_bool_op, i_cmp_eq, i_cmp_sig, i_rd_sel, i_rs1, i_op_b, i_buf⟩
    change wire 1 at i_rs1 i_op_b i_buf
    dsimp only [spec]
    constructor
    · intro t h_sel h_buf h_rs1 h_opb
      simp only [rtl, assign, h_sel, h_buf]
      generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1 × VVal .unsigned 1) = st_t
      revert h_rs1 h_opb
      generalize (i_rs1 t : VVal .unsigned 1) = a
      generalize (i_op_b t : VVal .unsigned 1) = b
      generalize i_bool_op t = bop; generalize i_cnt0 t = cnt0; generalize i_sub t = sub
      rcases st_t with ⟨⟨⟨cmv, cmx⟩⟩, ⟨⟨cyv, cyx⟩⟩⟩
      rcases a with ⟨⟨av, ax⟩⟩; rcases b with ⟨⟨bv, bx⟩⟩
      intro h_rs1 h_opb
      refine ⟨?_, ?_, ?_, ?_⟩ <;> (intro hb; subst hb; v05_decide)
    · intro t h_en0 h_sub0 h_c1 h_sub1 h_rs1 h_opb
      dsimp only [rtl, assign]
      simp only [always_posedge_succ]
      dsimp only [aluSeqNext, aluEvalAddAndCmp]
      rw [h_en0, h_sub0, h_c1, h_sub1]
      generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1 × VVal .unsigned 1) = st_t
      revert h_rs1 h_opb
      generalize (i_rs1 (t + 1) : VVal .unsigned 1) = a1
      generalize (i_op_b (t + 1) : VVal .unsigned 1) = b1
      generalize i_cmp_eq (t + 1) = ceq1; generalize i_cmp_sig (t + 1) = csig1
      rcases st_t with ⟨⟨⟨cmv, cmx⟩⟩, ⟨⟨cyv, cyx⟩⟩⟩
      rcases a1 with ⟨⟨av, ax⟩⟩; rcases b1 with ⟨⟨bv, bx⟩⟩
      intro h_rs1 h_opb
      refine ⟨?_, ?_, ?_⟩
      · intro hceq; subst hceq; v05_decide
      · intro hceq hcsig; subst hceq; subst hcsig; v05_decide
      · intro hceq hcsig; subst hceq; subst hcsig; v05_decide
  · -- 分支 2：W = 4
    rcases inp with ⟨i_en, i_cnt0, i_sub, i_bool_op, i_cmp_eq, i_cmp_sig, i_rd_sel, i_rs1, i_op_b, i_buf⟩
    change wire 4 at i_rs1 i_op_b i_buf
    dsimp only [spec]
    constructor
    · intro t h_sel h_buf h_rs1 h_opb
      simp only [rtl, assign, h_sel, h_buf]
      generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1 × VVal .unsigned 4) = st_t
      revert h_rs1 h_opb
      generalize (i_rs1 t : VVal .unsigned 4) = a
      generalize (i_op_b t : VVal .unsigned 4) = b
      generalize i_bool_op t = bop; generalize i_cnt0 t = cnt0; generalize i_sub t = sub
      rcases st_t with ⟨⟨⟨cmv, cmx⟩⟩, ⟨⟨cyv, cyx⟩⟩⟩
      rcases a with ⟨⟨av, ax⟩⟩; rcases b with ⟨⟨bv, bx⟩⟩
      intro h_rs1 h_opb
      refine ⟨?_, ?_, ?_, ?_⟩ <;> (intro hb; subst hb; v05_decide)
    · intro t h_en0 h_sub0 h_c1 h_sub1 h_rs1 h_opb
      dsimp only [rtl, assign]
      simp only [always_posedge_succ]
      dsimp only [aluSeqNext, aluEvalAddAndCmp]
      rw [h_en0, h_sub0, h_c1, h_sub1]
      generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1 × VVal .unsigned 4) = st_t
      revert h_rs1 h_opb
      generalize (i_rs1 (t + 1) : VVal .unsigned 4) = a1
      generalize (i_op_b (t + 1) : VVal .unsigned 4) = b1
      generalize i_cmp_eq (t + 1) = ceq1; generalize i_cmp_sig (t + 1) = csig1
      rcases st_t with ⟨⟨⟨cmv, cmx⟩⟩, ⟨⟨cyv, cyx⟩⟩⟩
      rcases a1 with ⟨⟨av, ax⟩⟩; rcases b1 with ⟨⟨bv, bx⟩⟩
      intro h_rs1 h_opb
      refine ⟨?_, ?_, ?_⟩
      · intro hceq; subst hceq; v05_decide
      · intro hceq hcsig; subst hceq; subst hcsig; v05_decide
      · intro hceq hcsig; subst hceq; subst hcsig; v05_decide

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{
    i_en := Signal.const 0, i_cnt0 := Signal.const 0, i_sub := Signal.const 0,
    i_bool_op := Signal.const 0, i_cmp_eq := Signal.const 0, i_cmp_sig := Signal.const 0,
    i_rd_sel := Signal.const 0, i_rs1 := Signal.const 0, i_op_b := Signal.const 0,
    i_buf := Signal.const 0
  }, trivial⟩
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  cases p with
  | mk W =>
    intro inp _
    exact satisfies_for_concrete_w W hp inp
  -- [PROOF_END]

end ServAlu
