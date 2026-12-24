/-
  MinVecMaxMergeSpec
  对应 `cases/minimal/rtl/min_vec_max_merge.v` 与 `MinimalCases.MinVecMaxMerge` 的 `Lean-SPEC` 及分层证明文件。

  严格演示“根目的驱动”的验证范式：
  1. **先证可复用辅助小定理（Sub-theorems）**：
     - 小定理 A（`elem_max_correct`）：解决单元素比较选择子电路 `elem_max` 的功能正确性；
     - 小定理 B（`vec_2_max_merge_lane` 与通用 `N` 通道归纳引理 `generateFold_lane_readback`）：
       先展示基础分块切片互不覆盖原理（如 `N = 2` 两元素合并），再归纳推广至任意长度 `N` 的并行通道解耦定理；
  2. **定义一句话式的 `Lean-SPEC`（`输入 -> 输出 -> Prop` 的 `def`）**：
     `def min_vec_max_merge_spec` 界定合法输出向量的集合；
  3. **紧接着 `Lean-SPEC` `def` 之后给出最终外置总 `theorem`**：
     `theorem min_vec_max_merge_satisfies_spec` 调用前置小定理，短短数行一步证出对**任意向量长度 `N` 与任意元素位宽 `ELEM_W`** 均成立！
-/
import MinVecMaxMerge

open Verilog05
open MinimalCases.MinVecMaxMerge

namespace MinimalSpec.MinVecMaxMerge

/-! ### 一、 辅助小定理层（先解决局部子问题，供最终主定理直接调用复用） -/

/-- 【辅助小定理 1：单元素最大值子电路定理】
    对任意元素位宽 `ELEM_W` 与任意两个不含 `X/Z` 未知态（`isTwoState`）的无符号元素 `a, b`，
    子函数 `elem_max a b` 输出必为确定二值态，且其无符号数值严格等于 `Nat.max a b`！ -/
theorem elem_max_correct {ELEM_W : parameter}
    (a b : VVal .unsigned ELEM_W)
    (ha : a.isTwoState = true)
    (hb : b.isTwoState = true) :
    (elem_max a b).isTwoState = true ∧
    (elem_max a b).valOf.toNat = Nat.max a.valOf.toNat b.valOf.toNat := by
  rcases a with ⟨⟨av, ax⟩⟩
  rcases b with ⟨⟨bv, bx⟩⟩
  simp only [VVal.isTwoState, FourVec.isTwoState, beq_iff_eq] at ha hb
  subst ha; subst hb
  -- 展开至 `FourVec.maxW` 层级后，利用 `generalize + subst` 消去依赖位宽 `FourVec.maxW ELEM_W ELEM_W = ELEM_W`
  dsimp only [elem_max, VVal.ge, VVal.le, VVal.combineSign]
  generalize hcw : FourVec.maxW ELEM_W ELEM_W = cw
  have hcw_eq : cw = ELEM_W := by simp [← hcw, FourVec.maxW]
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

/-- `BitVec` 底层窗口写后同址读还原引理：写入 `[start, start + len)` 后立即读取同一区间精确还原 `rhs`。 -/
private theorem bitvec_extract_update_same {totalW : Nat}
    (start len : Nat) (old : BitVec totalW) (rhs : BitVec len)
    (h_fit : start + len ≤ totalW) :
    let mask  : BitVec totalW := ((BitVec.allOnes len).zeroExtend totalW) <<< start
    let clear : BitVec totalW := ~~~mask
    (((old &&& clear) ||| (((rhs.zeroExtend totalW) <<< start) &&& mask)).extractLsb' start len) = rhs := by
  ext j hj
  have hj_tot : start + j < totalW := by omega
  have hsub : start + j - start = j := by omega
  have hnotlt : ¬(start + j < start) := by omega
  simp [hj, hj_tot, hsub, hnotlt]

/-- `BitVec` 底层不重叠高位窗口写入保低位引理：当 `readStart + len ≤ writeStart` 时，写高位窗口绝不改动低位已写好的切片。 -/
private theorem bitvec_extract_update_disjoint_lt {totalW : Nat}
    (readStart writeStart len : Nat) (old : BitVec totalW) (rhs : BitVec len)
    (h_disj : readStart + len ≤ writeStart)
    (h_fit  : readStart + len ≤ totalW) :
    let mask  : BitVec totalW := ((BitVec.allOnes len).zeroExtend totalW) <<< writeStart
    let clear : BitVec totalW := ~~~mask
    (((old &&& clear) ||| (((rhs.zeroExtend totalW) <<< writeStart) &&& mask)).extractLsb' readStart len) =
      old.extractLsb' readStart len := by
  ext j hj
  have hj_tot : readStart + j < totalW := by omega
  have hj_lt_w : readStart + j < writeStart := by omega
  simp [hj_tot, hj_lt_w]

/-- 四态 `VVal` 同通道写后读还原小引理。 -/
theorem slice_updateSlice_same {totalW : Nat}
    (start len : Nat) (old : VVal .unsigned totalW) (rhs : VVal .unsigned len)
    (h_fit : start + len ≤ totalW) :
    VVal.slice start len (VVal.updateSlice start len old rhs) = rhs := by
  rcases old with ⟨⟨ov, ox⟩⟩
  rcases rhs with ⟨⟨rv, rx⟩⟩
  simp only [VVal.slice, VVal.updateSlice, FourVec.extractSlice, FourVec.updateSlice,
    VVal.ext_iff, FourVec.ext_iff]
  exact ⟨bitvec_extract_update_same start len ov rv h_fit,
         bitvec_extract_update_same start len ox rx h_fit⟩

/-- 四态 `VVal` 不重叠高通道写入保低通道不变小引理。 -/
theorem slice_updateSlice_disjoint {totalW : Nat}
    (readStart writeStart len : Nat) (old : VVal .unsigned totalW) (rhs : VVal .unsigned len)
    (h_disj : readStart + len ≤ writeStart)
    (h_fit  : readStart + len ≤ totalW) :
    VVal.slice readStart len (VVal.updateSlice writeStart len old rhs) =
      VVal.slice readStart len old := by
  rcases old with ⟨⟨ov, ox⟩⟩
  rcases rhs with ⟨⟨rv, rx⟩⟩
  simp only [VVal.slice, VVal.updateSlice, FourVec.extractSlice, FourVec.updateSlice,
    VVal.ext_iff, FourVec.ext_iff]
  exact ⟨bitvec_extract_update_disjoint_lt readStart writeStart len ov rv h_disj h_fit,
         bitvec_extract_update_disjoint_lt readStart writeStart len ox rx h_disj h_fit⟩

/-- 【基础特例小定理：长度为 2 的双元素向量合并正确性】
    直观验证分块思路：先写第 0 个元素、再写第 1 个元素，两个通道各自独立还原 `elem_max`！ -/
theorem vec_len2_max_merge_correct {ELEM_W : parameter}
    (v1 v2 : VVal .unsigned (2 * ELEM_W))
    (hv1 : v1.isTwoState = true) (hv2 : v2.isTwoState = true) :
    let step0 := VVal.updateSlice (0 * ELEM_W) ELEM_W (0 : VVal .unsigned (2 * ELEM_W))
                   (elem_max (VVal.slice (0 * ELEM_W) ELEM_W v1) (VVal.slice (0 * ELEM_W) ELEM_W v2))
    let step1 := VVal.updateSlice (1 * ELEM_W) ELEM_W step0
                   (elem_max (VVal.slice (1 * ELEM_W) ELEM_W v1) (VVal.slice (1 * ELEM_W) ELEM_W v2))
    (VVal.slice (0 * ELEM_W) ELEM_W step1).valOf.toNat =
      Nat.max (VVal.slice (0 * ELEM_W) ELEM_W v1).valOf.toNat (VVal.slice (0 * ELEM_W) ELEM_W v2).valOf.toNat ∧
    (VVal.slice (1 * ELEM_W) ELEM_W step1).valOf.toNat =
      Nat.max (VVal.slice (1 * ELEM_W) ELEM_W v1).valOf.toNat (VVal.slice (1 * ELEM_W) ELEM_W v2).valOf.toNat := by
  have h_slice_ts : ∀ (start : Nat) (x : VVal .unsigned (2 * ELEM_W)),
      x.isTwoState = true → (VVal.slice start ELEM_W x).isTwoState = true := by
    intro start ⟨⟨xv, xx⟩⟩ hx
    simp only [VVal.isTwoState, FourVec.isTwoState, beq_iff_eq] at hx ⊢
    subst hx
    ext j hj
    simp
  dsimp only
  -- 第 0 通道经 `slice_updateSlice_disjoint` 穿透第 1 步，再由 `slice_updateSlice_same` + `elem_max_correct` 闭合
  rw [slice_updateSlice_disjoint (0 * ELEM_W) (1 * ELEM_W) ELEM_W _ _ (by omega) (by omega)]
  rw [slice_updateSlice_same (0 * ELEM_W) ELEM_W _ _ (by omega)]
  -- 第 1 通道直接由 `slice_updateSlice_same` + `elem_max_correct` 闭合
  rw [slice_updateSlice_same (1 * ELEM_W) ELEM_W _ _ (by omega)]
  exact ⟨(elem_max_correct _ _ (h_slice_ts _ v1 hv1) (h_slice_ts _ v2 hv2)).2,
         (elem_max_correct _ _ (h_slice_ts _ v1 hv1) (h_slice_ts _ v2 hv2)).2⟩

/-- `generateFoldAux` 尾递归后缀不破坏已写低通道的归纳保持引理。 -/
private theorem generateFoldAux_preserves_lower_lane {totalW ELEM_W : Nat}
    (laneFn : Nat → VVal .unsigned ELEM_W)
    (k : Nat) (hk_fit : k * ELEM_W + ELEM_W ≤ totalW) :
    ∀ (rem startNat : Nat) (acc : VVal .unsigned totalW),
      k < startNat →
      VVal.slice (k * ELEM_W) ELEM_W
        (generateFoldAux (Int.ofNat startNat) rem acc
          (fun (i : genvar) (cur : VVal .unsigned totalW) =>
            VVal.updateSlice (i.toNat * ELEM_W) ELEM_W cur (laneFn i.toNat))) =
      VVal.slice (k * ELEM_W) ELEM_W acc := by
  intro rem
  induction rem with
  | zero =>
    intro startNat acc _
    rfl
  | succ m ih =>
    intro startNat acc hlt
    have h_toNat : (Int.ofNat startNat).toNat = startNat := rfl
    have h_next : Int.ofNat startNat + 1 = Int.ofNat (startNat + 1) := rfl
    dsimp only [generateFoldAux]
    rw [h_toNat, h_next]
    rw [ih (startNat + 1) _ (by omega)]
    have h_disj : k * ELEM_W + ELEM_W ≤ startNat * ELEM_W := by
      have h1 : k + 1 ≤ startNat := by omega
      have h2 := Nat.mul_le_mul_right ELEM_W h1
      simpa [Nat.succ_mul] using h2
    exact slice_updateSlice_disjoint (k * ELEM_W) (startNat * ELEM_W) ELEM_W acc (laneFn startNat) h_disj hk_fit

/-- 【辅助小定理 2：任意长度 `N` 并行通道 `generateFold` 切片读回通用定理】
    不绑定 `elem_max`（任何逐元素 SIMD 运算均可直接复用！）：
    在宽度 `totalW ≥ N * ELEM_W` 的总线上，用 `generateFold N` 依次向第 `0 .. N - 1` 个通道写入 `laneFn i`，
    则对任意 `k < N`，读取第 `k` 个通道精确得到 `laneFn k`！ -/
theorem generateFold_lane_readback {totalW : Nat} (N ELEM_W : Nat)
    (init : VVal .unsigned totalW)
    (laneFn : Nat → VVal .unsigned ELEM_W)
    (h_tot : N * ELEM_W ≤ totalW) :
    ∀ k, k < N →
      VVal.slice (k * ELEM_W) ELEM_W
        (generateFold N init
          (fun (i : genvar) (acc : VVal .unsigned totalW) =>
            VVal.updateSlice (i.toNat * ELEM_W) ELEM_W acc (laneFn i.toNat))) =
      laneFn k := by
  -- 展开 `generateFold`，对前置起点 `startNat` 到末尾剩余步数 `rem`（满足 `startNat + rem = N`）做归纳
  have h_gen : ∀ (rem startNat : Nat) (acc : VVal .unsigned totalW),
      startNat + rem = N →
      ∀ k, startNat ≤ k → k < N →
        VVal.slice (k * ELEM_W) ELEM_W
          (generateFoldAux (Int.ofNat startNat) rem acc
            (fun (i : genvar) (cur : VVal .unsigned totalW) =>
              VVal.updateSlice (i.toNat * ELEM_W) ELEM_W cur (laneFn i.toNat))) =
        laneFn k := by
    intro rem
    induction rem with
    | zero =>
      intro startNat acc hsum k hge hlt
      omega
    | succ m ih =>
      intro startNat acc hsum k hge hlt
      have h_toNat : (Int.ofNat startNat).toNat = startNat := rfl
      have h_next : Int.ofNat startNat + 1 = Int.ofNat (startNat + 1) := rfl
      dsimp only [generateFoldAux]
      rw [h_toNat, h_next]
      by_cases heq : k = startNat
      · -- 情形 1：当前步恰写入目标通道 `k = startNat`，后续 `m` 步均在更高通道 `> k`，由保持引理与同址读回闭合！
        subst heq
        have hk_fit : k * ELEM_W + ELEM_W ≤ totalW := by
          have h1 : k + 1 ≤ N := by omega
          have h2 := Nat.mul_le_mul_right ELEM_W h1
          have h3 : k * ELEM_W + ELEM_W ≤ N * ELEM_W := by simpa [Nat.succ_mul] using h2
          omega
        rw [generateFoldAux_preserves_lower_lane laneFn k hk_fit m (k + 1) _ (by omega)]
        exact slice_updateSlice_same (k * ELEM_W) ELEM_W acc (laneFn k) hk_fit
      · -- 情形 2：目标通道在更靠后的迭代 `k ≥ startNat + 1`，直接由归纳假设 `ih` 给出
        exact ih (startNat + 1) _ (by omega) k (by omega) hlt
  intro k hk
  exact h_gen N 0 init (by omega) k (Nat.zero_le k) hk

/-- 四态无 X 向量切片二值保持小引理：二值向量的任意子切片依然是二值向量。 -/
theorem slice_preserves_isTwoState {w : Nat} (start len : Nat) (x : VVal .unsigned w)
    (hx : x.isTwoState = true) :
    (VVal.slice start len x).isTwoState = true := by
  rcases x with ⟨⟨xv, xx⟩⟩
  simp only [VVal.isTwoState, FourVec.isTwoState, beq_iff_eq] at hx ⊢
  subst hx
  ext j hj
  simp

/-! ### 二、 `Lean-SPEC` 定义与最终验证定理（紧挨布局：`def spec` → `theorem satisfies_spec`） -/

/-- 【Lean-SPEC】一句话式的“输入 -> 输出 -> Prop”规格定义（界定合格输出向量的集合）：
    对任意时钟周期 `t` 与任意元素下标 `k < N`，只要当拍输入向量 `v1`、`v2` 不含 `X/Z` 未知态，
    输出向量 `v3` 的第 `k` 个元素切片同样不含 `X/Z`，且其数值严格等于 `v1[k]` 与 `v2[k]` 的最大值！ -/
def min_vec_max_merge_spec (N ELEM_W : parameter)
    (inp : VecMaxIn N ELEM_W) (out : VecMaxOut N ELEM_W) : Prop :=
  ∀ (t : Nat) (k : Nat), k < N →
    (inp.v1 t).isTwoState = true →
    (inp.v2 t).isTwoState = true →
    let e1 := VVal.slice (k * ELEM_W) ELEM_W (inp.v1 t)
    let e2 := VVal.slice (k * ELEM_W) ELEM_W (inp.v2 t)
    let e3 := VVal.slice (k * ELEM_W) ELEM_W (out.v3 t)
    e3.isTwoState = true ∧
    e3.valOf.toNat = Nat.max e1.valOf.toNat e2.valOf.toNat

/-- 【最终总定理】紧接在 `min_vec_max_merge_spec` 之后：
    通过组合调用前置辅助小定理 `generateFold_lane_readback` 与 `elem_max_correct`，
    一次性证明对**任意向量长度 `N`、任意元素位宽 `ELEM_W` 及任意输入信号流 `inp`**，
    `Lean-RTL`（`min_vec_max_merge N ELEM_W inp`）均严格满足 `min_vec_max_merge_spec`！（100% 纯内核 `C3` 级证明） -/
theorem min_vec_max_merge_satisfies_spec (N ELEM_W : parameter) :
    ∀ (inp : VecMaxIn N ELEM_W),
      min_vec_max_merge_spec N ELEM_W inp (min_vec_max_merge N ELEM_W inp) := by
  intro inp t k hk hv1 hv2
  dsimp only [min_vec_max_merge]
  simp only [assign, VVal.assignTo_self]
  -- 第 1 步：调用【辅助小定理 2】，将 N 通道循环生成结果在第 k 通道的切片一步化简为第 k 通道的 `elem_max`
  have h_lane := generateFold_lane_readback N ELEM_W
    (0 : VVal .unsigned (N * ELEM_W))
    (fun idx =>
      elem_max (VVal.slice (idx * ELEM_W) ELEM_W (inp.v1 t))
               (VVal.slice (idx * ELEM_W) ELEM_W (inp.v2 t)))
    (Nat.le_refl _) k hk
  rw [h_lane]
  -- 第 2 步：调用【辅助小定理 1】，证明单通道 `elem_max` 输出二值且等于 `Nat.max`
  exact elem_max_correct _ _
    (slice_preserves_isTwoState _ _ _ hv1)
    (slice_preserves_isTwoState _ _ _ hv2)

end MinimalSpec.MinVecMaxMerge
