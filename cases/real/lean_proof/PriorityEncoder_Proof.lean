/-
  PriorityEncoder_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import PriorityEncoder_Rtl
import PriorityEncoder_Spec

open Verilog05

namespace PriorityEncoder

private def peCombEval (WIDTH : parameter) (LSB_HIGH_PRIORITY : parameter Bool)
    (input_unencoded : VVal .unsigned WIDTH) :
    VVal .unsigned 1 × VVal .unsigned (clog2 WIDTH) × VVal .unsigned WIDTH :=
  let LEVELS : localparam := peLevels WIDTH
  let W      : localparam := pePaddedW WIDTH
  let HALF_W : localparam := W / 2
  let input_padded : VVal .unsigned W := VVal.assignTo W .unsigned input_unencoded
  let init_arr : UnpackedArray LEVELS (VVal .unsigned HALF_W) := UnpackedArray.init 0
  let (sv0, se0) :=
    generateFold HALF_W ((0 : VVal .unsigned HALF_W), (0 : VVal .unsigned HALF_W))
      (fun (n : genvar) (acc : VVal .unsigned HALF_W × VVal .unsigned HALF_W) =>
        let nNat := n.toNat
        let v_bit : VVal .unsigned 1 := |ᵥ (input_padded⟦nNat * 2 + 1 : nNat * 2⟧)
        let e_bit : VVal .unsigned 1 :=
          generateIf LSB_HIGH_PRIORITY (!ᵥ (input_padded⟦nNat * 2⟧)) (input_padded⟦nNat * 2 + 1⟧)
        (VVal.updateBit nNat acc.1 v_bit, VVal.updateBit nNat acc.2 e_bit))
  let stage_valid_0 := init_arr.setAt 0 sv0
  let stage_enc_0   := init_arr.setAt 0 se0
  let (stage_valid, stage_enc) :=
    generateFold (LEVELS - 1) (stage_valid_0, stage_enc_0)
      (fun (l : genvar) (arrs : UnpackedArray LEVELS (VVal .unsigned HALF_W) ×
                                UnpackedArray LEVELS (VVal .unsigned HALF_W)) =>
        let lNat  := l.toNat
        let prevV := arrs.1.getAt (lNat - 1)
        let prevE := arrs.2.getAt (lNat - 1)
        let nodes := W / (2 * vpow 2 lNat)
        let (svL, seL) :=
          generateFold nodes ((0 : VVal .unsigned HALF_W), (0 : VVal .unsigned HALF_W))
            (fun (n : genvar) (cur : VVal .unsigned HALF_W × VVal .unsigned HALF_W) =>
              let nNat := n.toNat
              let v_bit : VVal .unsigned 1 := |ᵥ (prevV⟦nNat * 2 + 1 : nNat * 2⟧)
              let lo_enc : VVal .unsigned lNat := VVal.slice ((nNat * 2) * lNat) lNat prevE
              let hi_enc : VVal .unsigned lNat := VVal.slice ((nNat * 2 + 1) * lNat) lNat prevE
              let merged_enc : VVal .unsigned (1 + lNat) :=
                generateIf LSB_HIGH_PRIORITY
                  ((prevV⟦nNat * 2⟧) ?ᵥ ((0 : VVal .unsigned 1) ++ lo_enc) : ((1 : VVal .unsigned 1) ++ hi_enc))
                  ((prevV⟦nNat * 2 + 1⟧) ?ᵥ ((1 : VVal .unsigned 1) ++ hi_enc) : ((0 : VVal .unsigned 1) ++ lo_enc))
              (VVal.updateBit nNat cur.1 v_bit,
               VVal.updateSlice (nNat * (1 + lNat)) (1 + lNat) cur.2 merged_enc))
        (arrs.1.setAt lNat svL, arrs.2.setAt lNat seL))
      1
  let out_valid : VVal .unsigned 1 := (stage_valid.getAt (LEVELS - 1))⟦0⟧
  let out_enc   : VVal .unsigned (clog2 WIDTH) := VVal.slice 0 (clog2 WIDTH) (stage_enc.getAt (LEVELS - 1))
  let out_unenc : VVal .unsigned WIDTH := (1 : VVal .unsigned WIDTH) <<ᵥ out_enc
  (out_valid, out_enc, out_unenc)

private theorem pe_w4_at_cycle (lsbPrio : Bool) (sig : wire 4) (t : Nat) :
    let u := rtl { WIDTH := 4, LSB_HIGH_PRIORITY := lsbPrio } { input_unencoded := sig }
    let g := peCombEval 4 lsbPrio (sig t)
    u.output_valid t = g.1 ∧ u.output_encoded t = g.2.1 ∧ u.output_unencoded t = g.2.2 := by
  cases lsbPrio <;> exact ⟨rfl, rfl, rfl⟩

private theorem pe_w8_at_cycle (lsbPrio : Bool) (sig : wire 8) (t : Nat) :
    let u := rtl { WIDTH := 8, LSB_HIGH_PRIORITY := lsbPrio } { input_unencoded := sig }
    let g := peCombEval 8 lsbPrio (sig t)
    u.output_valid t = g.1 ∧ u.output_encoded t = g.2.1 ∧ u.output_unencoded t = g.2.2 := by
  cases lsbPrio <;> exact ⟨rfl, rfl, rfl⟩

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  refine ⟨{ input_unencoded := Signal.const 0 }, ?_⟩
  intro t
  simp [Signal.const, VVal.isTwoState, FourVec.isTwoState]
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  cases p with
  | mk WIDTH lsbPrio =>
    dsimp [valid_params] at hp
    rcases hp with rfl | rfl
    · intro ⟨sig⟩ h_env t
      have hx := h_env t
      change wire 4 at sig
      dsimp only [spec] at hx ⊢
      have ⟨hv, he, hu⟩ := pe_w4_at_cycle lsbPrio sig t
      rw [hv, he, hu]
      revert hx
      generalize sig t = x
      rcases x with ⟨⟨xv, xx⟩⟩
      intro hx
      cases lsbPrio <;> v05_decide [peCombEval]
    · intro ⟨sig⟩ h_env t
      have hx := h_env t
      change wire 8 at sig
      dsimp only [spec] at hx ⊢
      have ⟨hv, he, hu⟩ := pe_w8_at_cycle lsbPrio sig t
      rw [hv, he, hu]
      revert hx
      generalize sig t = x
      rcases x with ⟨⟨xv, xx⟩⟩
      intro hx
      cases lsbPrio <;> v05_decide [peCombEval]
  -- [PROOF_END]

end PriorityEncoder
