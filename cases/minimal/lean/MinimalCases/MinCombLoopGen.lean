/-
  MinimalCases.MinCombLoopGen
  极简纯组合验证模块 2：对照 `cases/minimal/verilog/min_comb_loop_gen.v`。
  集中验证保留原名的辅助与信号类型：`uwire`、`clog2`（`$clog2`）、`genvar`（`generate for`）、
  `integer`（过程块 `for` 循环与 32 位有符号累加）以及带 `?` 通配符的 `vcasez`。
-/
import Verilog05.Prelude

open Verilog05

namespace MinimalCases.MinCombLoopGen

structure Outputs (WIDTH : parameter := 4) where
  rev_out    : uwire WIDTH
  ones_cnt   : reg (clog2 WIDTH + 1)
  lead_idx   : reg 2
  lead_valid : reg

/-- 对照 Verilog 模块 `min_comb_loop_gen`（默认 `WIDTH = 4`）。 -/
def min_comb_loop_gen (WIDTH : parameter := 4)
    (din : wire WIDTH) : Outputs WIDTH :=
  -- 对照: genvar g; generate for (g = 0; g < WIDTH; g = g + 1) assign rev_out[g] = din[WIDTH - 1 - g];
  let rev_out : uwire WIDTH :=
    always_star fun t =>
      generateFold WIDTH (0 : VVal .unsigned WIDTH) fun (g : genvar) acc =>
        let gNat   : Nat := g.toNat
        let srcBit : VVal .unsigned 1 := (din t).bitConst (WIDTH - 1 - gNat)
        acc.updateSlice gNat 1 srcBit

  -- 对照: integer i, acc; always @(*) begin acc = 0; for (i = 0; i < WIDTH; i = i + 1) ...
  let ones_cnt : reg (clog2 WIDTH + 1) :=
    always_star fun t =>
      let acc : integer :=
        vfor WIDTH (0 : integer) fun (i : integer) (cur : integer) =>
          vif ((din t).bit i) (cur + (1 : integer)) cur
      acc.slice 0 (clog2 WIDTH + 1)

  -- 对照: always @(*) begin lead_valid = 1'b1; casez (rev_out) 4'b1???: ... endcase end
  let lead_blk : Signal (VVal .unsigned 2 × VVal .unsigned 1) :=
    always_star fun t =>
      vcasez (rev_out t)
        [ (VVal.ofBinStr 4 "1???", ((3 : VVal .unsigned 2), (1 : VVal .unsigned 1))),
          (VVal.ofBinStr 4 "01??", ((2 : VVal .unsigned 2), (1 : VVal .unsigned 1))),
          (VVal.ofBinStr 4 "001?", ((1 : VVal .unsigned 2), (1 : VVal .unsigned 1))),
          (VVal.ofBinStr 4 "0001", ((0 : VVal .unsigned 2), (1 : VVal .unsigned 1))) ]
        ((0 : VVal .unsigned 2), (0 : VVal .unsigned 1))

  let lead_idx   : reg 2 := fun t => (lead_blk t).1
  let lead_valid : reg   := fun t => (lead_blk t).2
  { rev_out, ones_cnt, lead_idx, lead_valid }

/-! ### 1. 典型输入激励仿真与波形输出 -/

def tb_din : wire 4 := Signal.ofList 0
  [ VVal.ofBinStr 4 "0000",
    VVal.ofBinStr 4 "0001",
    VVal.ofBinStr 4 "0110",
    VVal.ofBinStr 4 "1011",
    VVal.ofBinStr 4 "1111" ]

def tb_dut : Outputs 4 := min_comb_loop_gen 4 tb_din

#eval IO.println <| Signal.renderWaveTable 5
  [ Signal.probe "din"        tb_din,
    Signal.probe "rev_out"    tb_dut.rev_out,
    Signal.probe "ones_cnt"   tb_dut.ones_cnt,
    Signal.probe "lead_idx"   tb_dut.lead_idx,
    Signal.probe "lead_valid" tb_dut.lead_valid ]

/-! ### 2. 形式化定理验证 -/

/-- 定理 1（位反转对合性）：`genvar` 生成的位反转电路连续作用两次必然严格还原任意四态输入（含 `x`/`z` 位！）。 -/
theorem bit_reverse_involutive (din : wire 4) (t : Nat) :
    let stage1 := min_comb_loop_gen 4 din
    let stage2 := min_comb_loop_gen 4 stage1.rev_out
    stage2.rev_out t = din t := by
  rcases hD : din t with ⟨⟨dv, dx⟩⟩
  ext1; ext1 <;> simp [min_comb_loop_gen, hD] <;> bv_decide

/-- 定理 2（`integer` 循环计数上界与 `casez` 非零检测一致性）：
    对任意确定二值 4-bit 输入，`ones_cnt ≤ 4` 恒成立，且 `lead_valid == 1` 当且仅当输入非零！ -/
theorem popcount_bound_and_valid_iff_nonzero (din : wire 4) (t : Nat)
    (h2 : (din t).isTwoState = true) :
    let out := min_comb_loop_gen 4 din
    (VVal.le (out.ones_cnt t) (4 : VVal .unsigned 3)).vec = FourVec.ofBV 1#1 ∧
    ((VVal.eq (out.lead_valid t) (1 : VVal .unsigned 1)).vec =
     (VVal.ne (din t) (0 : VVal .unsigned 4)).vec) := by
  -- 预先将运行时字符串解析函数 `ofBinStr` 在具体通配模式字面量上计算为显式双平面常量（其中 `?` 编码为 `val=1, xz=1`），
  -- 从而使后续 `vcasez` 的 `casezMatch` 完全展开为纯 `BitVec` 位掩码比较，供 `bv_decide` 一步求解
  have hp1 : VVal.ofBinStr 4 "1???" = ⟨{ val := 0b1111#4, xz := 0b0111#4 }⟩ := rfl
  have hp2 : VVal.ofBinStr 4 "01??" = ⟨{ val := 0b0111#4, xz := 0b0011#4 }⟩ := rfl
  have hp3 : VVal.ofBinStr 4 "001?" = ⟨{ val := 0b0011#4, xz := 0b0001#4 }⟩ := rfl
  have hp4 : VVal.ofBinStr 4 "0001" = ⟨{ val := 0b0001#4, xz := 0b0000#4 }⟩ := rfl
  dsimp [min_comb_loop_gen, always_star]
  rw [hp1, hp2, hp3, hp4]
  -- 注意先 `revert h2` 再解构 `din t`，确保二值假设 `h2` 同步改写为 `dx = 0#4`
  revert h2
  rcases din t with ⟨⟨dv, dx⟩⟩
  intro h2
  simp [FourVec.ext_iff, BitVec.allOnes] at h2 ⊢
  refine ⟨⟨by bv_decide, by bv_decide⟩, ⟨by bv_decide, by bv_decide⟩⟩

end MinimalCases.MinCombLoopGen
