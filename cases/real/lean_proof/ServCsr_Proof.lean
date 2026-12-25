/-
  ServCsr_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import ServCsr_Rtl
import ServCsr_Spec

open Verilog05

namespace ServCsr

private theorem w1_trap_mret_roundtrip (inp : InputPorts { RESET_STRATEGY := "MINI", W := 1 })
    (t : Nat) (mie_bit : VVal .unsigned 1) (h_mb2 : mie_bit.isTwoState = true)
    (h0_trap : inp.i_trap t = 0) (h0_mret : inp.i_mret t = 0)
    (h0_mst : inp.i_mstatus_en t = 1) (h0_c3 : inp.i_cnt3 t = 1) (h0_en : inp.i_en t = 1)
    (h0_src : inp.i_csr_source t = CSR_SOURCE_EXT) (h0_dsel : inp.i_csr_d_sel t = 1) (h0_imm : inp.i_csr_imm t = mie_bit)
    (h1_trap : inp.i_trap (t + 1) = 1) (h1_done : inp.i_cnt_done (t + 1) = 1)
    (h2_trap : inp.i_trap (t + 2) = 0) (h2_mret : inp.i_mret (t + 2) = 1)
    (h2_mst : inp.i_mstatus_en (t + 2) = 1) (h2_mca : inp.i_mcause_en (t + 2) = 0)
    (h2_en : inp.i_en (t + 2) = 1) (h2_c3 : inp.i_cnt3 (t + 2) = 1)
    (h2_c11 : inp.i_cnt11 (t + 2) = 0) (h2_c12 : inp.i_cnt12 (t + 2) = 0) (h2_rf : inp.i_rf_csr_out (t + 2) = 0)
    (h3_mst : inp.i_mstatus_en (t + 3) = 1) (h3_mca : inp.i_mcause_en (t + 3) = 0)
    (h3_en : inp.i_en (t + 3) = 1) (h3_c3 : inp.i_cnt3 (t + 3) = 1)
    (h3_c11 : inp.i_cnt11 (t + 3) = 0) (h3_c12 : inp.i_cnt12 (t + 3) = 0) (h3_rf : inp.i_rf_csr_out (t + 3) = 0) :
    let u := rtl { RESET_STRATEGY := "MINI", W := 1 } inp
    u.o_q (t + 2) = 0 ∧ u.o_q (t + 3) = mie_bit := by
  let regs := always_posedge (csrSeqNext { RESET_STRATEGY := "MINI", W := 1 } inp) HasInitX.initX
  have h1_mie : (regs (t + 1)).mstatus_mie = mie_bit := by
    change (csrSeqNext { RESET_STRATEGY := "MINI", W := 1 } inp t (regs t)).mstatus_mie = mie_bit
    dsimp only [csrSeqNext, csrEvalComb]
    simp only [↓reduceDIte]
    rw [h0_trap, h0_mret, h0_mst, h0_c3, h0_en, h0_src, h0_dsel, h0_imm]
    generalize regs t = s0
    revert h_mb2
    rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
    rcases s0 with ⟨_, ⟨⟨miev, miex⟩⟩, ⟨⟨mpiev, mpiex⟩⟩, _, _, _, _⟩
    intro h_mb2
    v05_decide [CSR_SOURCE_EXT]
  have h2_mie : (regs (t + 2)).mstatus_mie = 0 := by
    change (csrSeqNext { RESET_STRATEGY := "MINI", W := 1 } inp (t + 1) (regs (t + 1))).mstatus_mie = 0
    dsimp only [csrSeqNext, csrEvalComb]
    simp only [↓reduceDIte]
    rw [h1_trap, h1_done, h1_mie]
    generalize regs (t + 1) = s1
    generalize inp.i_mstatus_en (t + 1) = mst1; generalize inp.i_cnt3 (t + 1) = c3_1
    generalize inp.i_en (t + 1) = en1;          generalize inp.i_mret (t + 1) = mr1
    generalize inp.i_csr_d_sel (t + 1) = ds1;   generalize inp.i_csr_imm (t + 1) = im1
    generalize inp.i_rs1 (t + 1) = rs1;         generalize inp.i_cnt11 (t + 1) = c11_1
    generalize inp.i_cnt12 (t + 1) = c12_1;     generalize inp.i_rf_csr_out (t + 1) = rf1
    generalize inp.i_mcause_en (t + 1) = mca1;  generalize inp.i_cnt0to3 (t + 1) = c03_1
    generalize inp.i_csr_source (t + 1) = src1
    rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
    rcases s1 with ⟨_, _, ⟨⟨mpiev, mpiex⟩⟩, _, ⟨⟨mc31v, mc31x⟩⟩, ⟨⟨mc30v, mc30x⟩⟩, _⟩
    rcases mst1 with ⟨⟨v1, x1⟩⟩; rcases c3_1 with ⟨⟨v2, x2⟩⟩; rcases en1 with ⟨⟨v3, x3⟩⟩
    rcases mr1 with ⟨⟨v4, x4⟩⟩;  rcases ds1 with ⟨⟨v5, x5⟩⟩;  rcases im1 with ⟨⟨v6, x6⟩⟩
    rcases rs1 with ⟨⟨v7, x7⟩⟩;  rcases c11_1 with ⟨⟨v8, x8⟩⟩; rcases c12_1 with ⟨⟨v9, x9⟩⟩
    rcases rf1 with ⟨⟨v10, x10⟩⟩; rcases mca1 with ⟨⟨v11, x11⟩⟩; rcases c03_1 with ⟨⟨v12, x12⟩⟩
    rcases src1 with ⟨⟨v13, x13⟩⟩
    v05_decide [CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR, CSR_SOURCE_CSR]
  have h2_mpie : (regs (t + 2)).mstatus_mpie = mie_bit := by
    change (csrSeqNext { RESET_STRATEGY := "MINI", W := 1 } inp (t + 1) (regs (t + 1))).mstatus_mpie = mie_bit
    dsimp only [csrSeqNext]
    rw [h1_trap, h1_done, h1_mie]
    generalize (regs (t + 1)).mstatus_mpie = mp1
    rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
    rcases mp1 with ⟨⟨mpv, mpx⟩⟩
    v05_decide
  have h3_mie : (regs (t + 3)).mstatus_mie = mie_bit := by
    change (csrSeqNext { RESET_STRATEGY := "MINI", W := 1 } inp (t + 2) (regs (t + 2))).mstatus_mie = mie_bit
    dsimp only [csrSeqNext, csrEvalComb]
    simp only [↓reduceDIte]
    rw [h2_trap, h2_mret, h2_mst, h2_mca, h2_en, h2_c3, h2_c11, h2_c12, h2_rf, h2_mie, h2_mpie]
    generalize inp.i_csr_d_sel (t + 2) = ds2;  generalize inp.i_csr_imm (t + 2) = im2
    generalize inp.i_rs1 (t + 2) = rs2;        generalize inp.i_cnt_done (t + 2) = cd2
    generalize inp.i_cnt0to3 (t + 2) = c03_2;  generalize inp.i_csr_source (t + 2) = src2
    generalize regs (t + 2) = s2
    revert h_mb2
    rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
    rcases s2 with ⟨_, _, _, _, ⟨⟨mc31v, mc31x⟩⟩, ⟨⟨mc30v, mc30x⟩⟩, _⟩
    rcases ds2 with ⟨⟨v1, x1⟩⟩; rcases im2 with ⟨⟨v2, x2⟩⟩; rcases rs2 with ⟨⟨v3, x3⟩⟩
    rcases cd2 with ⟨⟨v4, x4⟩⟩; rcases c03_2 with ⟨⟨v5, x5⟩⟩; rcases src2 with ⟨⟨v6, x6⟩⟩
    intro h_mb2
    v05_decide [CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR, CSR_SOURCE_CSR]
  dsimp only [rtl, assign, csrEvalComb]
  simp only [↓reduceDIte, VVal.assignTo_self]
  change (let s2 := regs (t + 2); let s3 := regs (t + 3)
          ((repBit 1 ((inp.i_mstatus_en (t + 2)) &&& (inp.i_en (t + 2))) &&&
            VVal.castWidth _ ((s2.mstatus_mie &&& (inp.i_cnt3 (t + 2))) ||| ((inp.i_cnt11 (t + 2)) ||| (inp.i_cnt12 (t + 2))))) |||
           (inp.i_rf_csr_out (t + 2)) |||
           (repBit 1 ((inp.i_mcause_en (t + 2)) &&& (inp.i_en (t + 2))) &&& _)) = 0 ∧
          ((repBit 1 ((inp.i_mstatus_en (t + 3)) &&& (inp.i_en (t + 3))) &&&
            VVal.castWidth _ ((s3.mstatus_mie &&& (inp.i_cnt3 (t + 3))) ||| ((inp.i_cnt11 (t + 3)) ||| (inp.i_cnt12 (t + 3))))) |||
           (inp.i_rf_csr_out (t + 3)) |||
           (repBit 1 ((inp.i_mcause_en (t + 3)) &&& (inp.i_en (t + 3))) &&& _)) = mie_bit)
  dsimp only
  rw [h2_mst, h2_mca, h2_en, h2_c3, h2_c11, h2_c12, h2_rf, h2_mie,
      h3_mst, h3_mca, h3_en, h3_c3, h3_c11, h3_c12, h3_rf, h3_mie]
  generalize inp.i_cnt0to3 (t + 2) = c03_2;  generalize inp.i_cnt_done (t + 2) = cd2
  generalize inp.i_cnt0to3 (t + 3) = c03_3;  generalize inp.i_cnt_done (t + 3) = cd3
  generalize regs (t + 2) = s2;              generalize regs (t + 3) = s3
  revert h_mb2
  rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
  rcases s2 with ⟨_, _, _, _, ⟨⟨mc31v2, mc31x2⟩⟩, ⟨⟨mc30v2, mc30x2⟩⟩, _⟩
  rcases s3 with ⟨_, _, _, _, ⟨⟨mc31v3, mc31x3⟩⟩, ⟨⟨mc30v3, mc30x3⟩⟩, _⟩
  rcases c03_2 with ⟨⟨v1, x1⟩⟩; rcases cd2 with ⟨⟨v2, x2⟩⟩
  rcases c03_3 with ⟨⟨v3, x3⟩⟩; rcases cd3 with ⟨⟨v4, x4⟩⟩
  intro h_mb2
  v05_decide

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{
    i_rst := Signal.const 0, i_trig_irq := Signal.const 0, i_en := Signal.const 0,
    i_cnt0to3 := Signal.const 0, i_cnt3 := Signal.const 0, i_cnt7 := Signal.const 0,
    i_cnt11 := Signal.const 0, i_cnt12 := Signal.const 0, i_cnt_done := Signal.const 0,
    i_mem_op := Signal.const 0, i_mtip := Signal.const 0, i_trap := Signal.const 0,
    i_e_op := Signal.const 0, i_ebreak := Signal.const 0, i_mem_cmd := Signal.const 0,
    i_mstatus_en := Signal.const 0, i_mie_en := Signal.const 0, i_mcause_en := Signal.const 0,
    i_csr_source := Signal.const 0, i_mret := Signal.const 0, i_csr_d_sel := Signal.const 0,
    i_rf_csr_out := Signal.const 0, i_csr_imm := Signal.const 0, i_rs1 := Signal.const 0
  }, trivial⟩
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  cases p with
  | mk rstStrat W =>
    dsimp [valid_params] at hp
    rcases hp with ⟨rfl, rfl | rfl⟩
    · -- W = 1
      intro inp _
      constructor
      · intro t h_mst h_mca h_dsel h_rf2 h_rs2
        dsimp only [rtl, assign, csrEvalComb]
        simp only [↓reduceDIte]
        rw [h_mst, h_mca, h_dsel]
        generalize (always_posedge _ HasInitX.initX t : CsrState) = st_t
        revert h_rf2 h_rs2
        generalize inp.i_rf_csr_out t = old_csr
        generalize inp.i_rs1 t        = rs1_v
        generalize inp.i_csr_source t = src_v
        generalize inp.i_en t         = en_v
        rcases st_t    with ⟨irq, mie, mpie, mtie, mc31, mc30, tirq⟩
        rcases old_csr with ⟨⟨ov, ox⟩⟩
        rcases rs1_v   with ⟨⟨rv, rx⟩⟩
        intro h_rf2 h_rs2
        refine ⟨by v05_decide, ?_, ?_, ?_, ?_⟩ <;>
          (intro hsrc; subst hsrc; v05_decide [CSR_SOURCE_CSR, CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR])
      · intro h1 t mie_bit h_mb2 h0_tr h0_mr h0_mst h0_c3 h0_en h0_src h0_ds h0_imm
              h1_tr h1_dn h2_tr h2_mr h2_mst h2_mca h2_en h2_c3 h2_c11 h2_c12 h2_rf
              h3_mst h3_mca h3_en h3_c3 h3_c11 h3_c12 h3_rf
        have h1_rfl : h1 = rfl := Subsingleton.elim _ _
        subst h1_rfl
        exact w1_trap_mret_roundtrip inp t mie_bit h_mb2
          h0_tr h0_mr h0_mst h0_c3 h0_en h0_src h0_ds h0_imm
          h1_tr h1_dn h2_tr h2_mr h2_mst h2_mca h2_en h2_c3 h2_c11 h2_c12 h2_rf
          h3_mst h3_mca h3_en h3_c3 h3_c11 h3_c12 h3_rf
    · -- W = 4
      intro inp _
      constructor
      · intro t h_mst h_mca h_dsel h_rf2 h_rs2
        dsimp only [rtl, assign, csrEvalComb]
        simp only [↓reduceDIte, Nat.reduceEqDiff]
        rw [h_mst, h_mca, h_dsel]
        generalize (always_posedge _ HasInitX.initX t : CsrState) = st_t
        revert h_rf2 h_rs2
        generalize inp.i_rf_csr_out t = old_csr
        generalize inp.i_rs1 t        = rs1_v
        generalize inp.i_csr_source t = src_v
        generalize inp.i_en t         = en_v
        rcases st_t    with ⟨irq, mie, mpie, mtie, mc31, mc30, tirq⟩
        rcases old_csr with ⟨⟨ov, ox⟩⟩
        rcases rs1_v   with ⟨⟨rv, rx⟩⟩
        intro h_rf2 h_rs2
        refine ⟨by v05_decide, ?_, ?_, ?_, ?_⟩ <;>
          (intro hsrc; subst hsrc; v05_decide [CSR_SOURCE_CSR, CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR])
      · intro h1; cases h1
  -- [PROOF_END]

end ServCsr
