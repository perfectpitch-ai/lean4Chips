/-
  MinimalCases.MinSeqCounter
  极简同步时序验证模块 1：对照 `cases/minimal/verilog/min_seq_counter.v`。
  验证 `always_posedge` 的上电第 0 拍 `'bx` 初态、同步复位、并行加载、饱和自增，
  并使用 `always_posedge_invariant` + `bv_decide` 证明覆盖无限周期 `∀ t ≥ 1` 的时序安全不变式！
-/
import Verilog05.Prelude

open Verilog05

namespace MinimalCases.MinSeqCounter

structure Outputs (WIDTH : parameter := 4) where
  count    : reg WIDTH
  at_limit : wire

/-- 对照 Verilog 模块 `min_seq_counter`。 -/
def min_seq_counter (WIDTH : parameter := 4)
    (rst      : wire)
    (en       : wire)
    (load     : wire)
    (load_val : wire WIDTH)
    (limit    : wire WIDTH) : Outputs WIDTH :=
  -- 对照: always @(posedge clk) begin if (rst) ... else if (load) ... else if (en) ... end
  let count : reg WIDTH :=
    always_posedge fun t cnt_prev =>
      let at_lim_now : VVal .unsigned 1 := VVal.ge cnt_prev (limit t)
      let inc_or_sat : VVal .unsigned WIDTH :=
        vif (VVal.lnot at_lim_now) (cnt_prev + (1 : VVal .unsigned WIDTH)) (limit t)
      vif (rst t)  (0 : VVal .unsigned WIDTH) <|
      vif (load t) (load_val t) <|
      vif (en t)   inc_or_sat
        cnt_prev

  -- 对照: assign at_limit = (count >= limit);
  let at_limit : wire := assign (Signal.ge count limit)
  { count, at_limit }

/-! ### 1. 8 拍时序激励仿真（观察第 0 拍 `'bx` 上电态 → 第 1 拍复位清零 → 饱和计数 → 并行加载） -/

def tb_rst      : wire   := Signal.ofList 0 [1, 0, 0, 0, 0, 0, 0, 0]
def tb_en       : wire   := Signal.ofList 0 [0, 1, 1, 1, 1, 0, 1, 1]
def tb_load     : wire   := Signal.ofList 0 [0, 0, 0, 0, 0, 1, 0, 0]
def tb_load_val : wire 4 := Signal.ofList 0 [0, 0, 0, 0, 0, 1, 0, 0]
def tb_limit    : wire 4 := Signal.const 3

def tb_dut : Outputs 4 :=
  min_seq_counter 4 tb_rst tb_en tb_load tb_load_val tb_limit

#eval IO.println <| Signal.renderWaveTable 8
  [ Signal.probe "rst"      tb_rst,
    Signal.probe "en"       tb_en,
    Signal.probe "load"     tb_load,
    Signal.probe "load_val" tb_load_val,
    Signal.probe "limit"    tb_limit,
    Signal.probe "count"    tb_dut.count,
    Signal.probe "at_limit" tb_dut.at_limit ]

/-! ### 2. 无限周期时序安全归纳证明（`∀ t ≥ 1`） -/

/-- 单步引理：只要当拍寄存器值 `cnt` 是二值确定态且 `cnt ≤ lim`，且当拍控制信号 `rst, en` 为二值确定态、`load = 0`，
    则下一拍计数值必然仍为二值确定态且严格满足 `next_cnt ≤ lim`（无溢出回绕、无 `x` 污染）。 -/
theorem counter_step_preserves_bound
    (cnt lim lv : VVal .unsigned 4) (r e : VVal .unsigned 1)
    (h_cnt2 : cnt.isTwoState = true)
    (h_lim2 : lim.isTwoState = true)
    (h_r2   : r.isTwoState = true)
    (h_e2   : e.isTwoState = true)
    (h_le   : (VVal.le cnt lim).vec = FourVec.ofBV 1#1) :
    let at_lim := VVal.ge cnt lim
    let inc    := vif (VVal.lnot at_lim) (cnt + 1) lim
    let nxt    := vif r 0 (vif (0 : VVal .unsigned 1) lv (vif e inc cnt))
    nxt.isTwoState = true ∧ (VVal.le nxt lim).vec = FourVec.ofBV 1#1 := by
  rcases cnt with ⟨⟨cv, cx⟩⟩
  rcases lim with ⟨⟨mv, mx⟩⟩
  rcases lv  with ⟨⟨lvv, lvx⟩⟩
  rcases r   with ⟨⟨rv, rx⟩⟩
  rcases e   with ⟨⟨ev, ex⟩⟩
  simp [FourVec.ext_iff, BitVec.allOnes] at h_cnt2 h_lim2 h_r2 h_e2 h_le ⊢
  refine ⟨by bv_decide, ⟨by bv_decide, by bv_decide⟩⟩

/-- 全局无限周期安全定理：
    只要第 `0` 拍施加同步复位 `rst 0 = 1`，且后续所有周期无并行加载（`load t = 0`）、上限固定为二值常数 `lim`，
    则对于**所有未来时钟周期 `t ≥ 1`（直至无穷）**，计数器输出完全消除上电 `'bx` 态且永远不超过饱和上限 `lim`！ -/
theorem counter_global_safety
    (rst en load : wire) (load_val : wire 4) (lim : VVal .unsigned 4)
    (h_lim2  : lim.isTwoState = true)
    (h_rst0  : rst 0 = 1)
    (h_ctrl2 : ∀ t, t ≥ 1 → (rst t).isTwoState = true ∧ (en t).isTwoState = true)
    (h_nload : ∀ t, t ≥ 1 → load t = 0) :
    let dut := min_seq_counter 4 rst en load load_val (Signal.const lim)
    ∀ t, t ≥ 1 →
      (dut.count t).isTwoState = true ∧
      (VVal.le (dut.count t) lim).vec = FourVec.ofBV 1#1 := by
  dsimp only [min_seq_counter]
  apply always_posedge_invariant
    (P := fun (c : VVal .unsigned 4) =>
      c.isTwoState = true ∧ (VVal.le c lim).vec = FourVec.ofBV 1#1)
    (t₀ := 1)
  · -- 基例 (t = 1)：第 0 拍 `rst 0 = 1` 将任意上电 `'bx` 清零为 `0 ≤ lim`
    rcases lim with ⟨⟨mv, mx⟩⟩
    simp [always_posedge, h_rst0, FourVec.ext_iff, BitVec.allOnes] at h_lim2 ⊢
    refine ⟨by bv_decide, by bv_decide⟩
  · -- 归纳步 (t → t + 1)：对任意周期 `t ≥ 1` 调用单步 `bv_decide` 引理
    intro t ht h_inv
    rw [h_nload t ht]
    have ⟨hr2, he2⟩ := h_ctrl2 t ht
    exact counter_step_preserves_bound _ lim (load_val t) (rst t) (en t)
      h_inv.1 h_lim2 hr2 he2 h_inv.2

end MinimalCases.MinSeqCounter
