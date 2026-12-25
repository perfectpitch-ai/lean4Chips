/-
  MinVecMaxMerge_Proof
  [Step 4: 翻译器稳态生成锁定定理签名外壳 -> 自动策略试探 / Prover-LLM 受限填空证明]

  职责边界与防作弊约束：
  - 证明阶段将 `MinVecMaxMerge_Ports`、`MinVecMaxMerge_Rtl`、`MinVecMaxMerge_Spec` 视为只读锁定；
  - `env_realizable` 与 `satisfies_spec` 的定理签名由翻译器按统一模板机械生成，严禁改动；
  - 仅允许在上方补充局部 `private` 引理（或复用 `./theorems/` 公共定理库）并填写 `[PROOF_START .. PROOF_END]` 槽位。
-/
import MinVecMaxMerge_Rtl
import MinVecMaxMerge_Spec
import Theorems_BitSlice

open Verilog05
open Theorems.BitSlice

namespace MinVecMaxMerge

/-! ### 局部辅助子定理区 -/

/-- 单通道最大值选择器局部正确性小定理：在二值输入下输出二值且数值等于 `Nat.max`。 -/
private theorem elem_max_correct {w : parameter}
    (a b : VVal .unsigned w)
    (ha : a.isTwoState = true)
    (hb : b.isTwoState = true) :
    (elem_max a b).isTwoState = true ∧
    (elem_max a b).valOf.toNat = Nat.max a.valOf.toNat b.valOf.toNat := by
  rcases a with ⟨⟨av, ax⟩⟩
  rcases b with ⟨⟨bv, bx⟩⟩
  simp only [VVal.isTwoState, FourVec.isTwoState, beq_iff_eq] at ha hb
  subst ha; subst hb
  dsimp only [elem_max, VVal.ge, VVal.le, VVal.combineSign]
  generalize hcw : FourVec.maxW w w = cw
  have hcw_eq : cw = w := by simp [← hcw, FourVec.maxW]
  subst hcw_eq
  simp only [VVal.resizeInCtx, FourVec.zeroExtend, BitVec.setWidth_eq]
  by_cases hle : bv.ule av = true
  · have hnat : bv.toNat ≤ av.toNat := by
      simpa [BitVec.ule_eq_decide] using hle
    simp [FourVec.ule, VVal.mux, FourVec.mux, FourVec.redOr, FourVec.isOneMask, FourVec.isZeroMask,
      VVal.isTwoState, FourVec.isTwoState, VVal.valOf, hle, Nat.max_eq_left hnat]
  · have hfls : bv.ule av = false := Bool.eq_false_iff.mpr hle
    have hnat : av.toNat ≤ bv.toNat := by
      have hnot : ¬(bv.toNat ≤ av.toNat) := by
        simpa [BitVec.ule_eq_decide] using hle
      omega
    simp [FourVec.ule, VVal.mux, FourVec.mux, FourVec.redOr, FourVec.isOneMask, FourVec.isZeroMask,
      VVal.isTwoState, FourVec.isTwoState, VVal.valOf, hfls, Nat.max_eq_right hnat]

/-! ### 翻译器稳态生成的锁定必考题签名（严禁修改签名行） -/

/-- 必考题 1（非空真见证）：证明 `assume_env` 输入前提本身可满足、非自相矛盾。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  refine ⟨{ v1 := Signal.const 0, v2 := Signal.const 0 }, ?_⟩
  intro t
  simp [Signal.const, VVal.isTwoState, FourVec.isTwoState]
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）：证明对任意合法参数 `p` 与满足 `assume_env` 的输入流 `inp`，`rtl` 严格满足 `spec`。 -/
theorem satisfies_spec (p : Params) (_hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  intro inp h_env t k hk
  have ⟨hv1, hv2⟩ := h_env t
  dsimp only [rtl]
  simp only [assign, VVal.assignTo_self]
  rw [generateFold_lane_readback p.N p.ELEM_W
        (0 : VVal .unsigned (p.N * p.ELEM_W))
        (fun idx =>
          elem_max (VVal.slice (idx * p.ELEM_W) p.ELEM_W (inp.v1 t))
                   (VVal.slice (idx * p.ELEM_W) p.ELEM_W (inp.v2 t)))
        (Nat.le_refl _) k hk]
  exact elem_max_correct _ _
    (slice_preserves_isTwoState _ _ _ hv1)
    (slice_preserves_isTwoState _ _ _ hv2)
  -- [PROOF_END]

end MinVecMaxMerge
