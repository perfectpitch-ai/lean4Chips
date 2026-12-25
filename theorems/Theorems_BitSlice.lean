/-
  Theorems_BitSlice
  跨模块通用硬件定理库（`./theorems/`）—— 分块位切片读写与 `generateFold` 多通道并行解耦定理。

  设计准则：
  - 本文件不绑定任何具体芯片模块名（如 `MinVecMaxMerge` 等），仅针对 `Verilog05` 底座的
    `VVal.slice`、`VVal.updateSlice`、`VVal.isTwoState` 与 `generateFold` 提供模块无关的纯内核 `C3` 定理；
  - 任何包含 `generate for` + `[i*W +: W]` 并行通道读写的 SIMD、总线交叉矩阵、字节掩码模块均可直接 `import Theorems_BitSlice` 一行复用。
-/
import Verilog05.Prelude

open Verilog05

namespace Theorems.BitSlice

/-- `BitVec` 底层窗口写后同址读还原引理：写入 `[start, start + len)` 后读取同一区间精确还原 `rhs`。 -/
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

/-- `BitVec` 底层不重叠高位窗口写入保低位引理：当 `readStart + len ≤ writeStart` 时，写高位窗口不改动低位切片。 -/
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

/-- 【通用引理 1】四态 `VVal` 同通道写后读还原定理。 -/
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

/-- 【通用引理 2】四态 `VVal` 不重叠高通道写入保低通道不变定理。 -/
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

/-- 【通用引理 3】四态二值性切片保持定理：无 `X/Z` 向量的任意子切片依然无 `X/Z`。 -/
theorem slice_preserves_isTwoState {w : Nat} (start len : Nat) (x : VVal .unsigned w)
    (hx : x.isTwoState = true) :
    (VVal.slice start len x).isTwoState = true := by
  rcases x with ⟨⟨xv, xx⟩⟩
  simp only [VVal.isTwoState, FourVec.isTwoState, beq_iff_eq] at hx ⊢
  subst hx
  ext j hj
  simp

/-- `generateFoldAux` 后缀迭代不破坏已写低通道的归纳保持引理。 -/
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

/-- 【通用主定理】任意长度 `N` 并行通道 `generateFold` 切片读回定理：
    在宽度 `totalW ≥ N * ELEM_W` 的总线上，用 `generateFold N` 依次向第 `0 .. N - 1` 通道写入 `laneFn i`，
    则对任意 `k < N`，读取第 `k` 通道精确还原 `laneFn k`。 -/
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
      · subst heq
        have hk_fit : k * ELEM_W + ELEM_W ≤ totalW := by
          have h1 : k + 1 ≤ N := by omega
          have h2 := Nat.mul_le_mul_right ELEM_W h1
          have h3 : k * ELEM_W + ELEM_W ≤ N * ELEM_W := by simpa [Nat.succ_mul] using h2
          omega
        rw [generateFoldAux_preserves_lower_lane laneFn k hk_fit m (k + 1) _ (by omega)]
        exact slice_updateSlice_same (k * ELEM_W) ELEM_W acc (laneFn k) hk_fit
      · exact ih (startNat + 1) _ (by omega) k (by omega) hlt
  intro k hk
  exact h_gen N 0 init (by omega) k (Nat.zero_le k) hk

end Theorems.BitSlice
