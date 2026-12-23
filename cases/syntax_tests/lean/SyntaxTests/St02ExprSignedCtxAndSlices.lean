/-
  SyntaxTests.St02ExprSignedCtxAndSlices
  极端语法测试模块 02：对照 `cases/syntax_tests/verilog/st02_expr_signed_ctx_and_slices.v`
  覆盖要点：
  - [S1] 有符号/无符号异构位宽 ANSI 端口束（含 `output reg [7:0] out_patched`）
  - [S2] 全部 6 种一元归约算子：`&ᵥ, ~&ᵥ, |ᵥ, ~|ᵥ, ^ᵥ, ~^ᵥ`
  - [S3] 二补数取负 `-s_a` 与按位同或 `^^^~`（`~^`）
  - [S4] 逻辑算子（`!ᵥ, &&ᵥ, ||ᵥ`）与四态全等/不全等（`===ᵥ, !==ᵥ`）
  - [S5] IEEE 1364-2005 第 5.5.1 节**无符号传染陷阱**（`s_a < u_b` vs `s_a < $signed(u_b)`）
  - [S6] 有符号算术右移 `>>>ᵥ` vs 强制零填充逻辑右移 `>>ᵥ`
  - [S7..S11] 左值拼接 5-bit 上下文进位加法、有符号安全除/余、多比特嵌套重复 `{2{...}}`、动态 `+:` / `-:` 读写
-/
import Verilog05.Prelude

open Verilog05

namespace SyntaxTests.St02ExprSignedCtxAndSlices

-- [S1] 混合有符号与无符号的原名信号端口定义
structure St02In where
  s_a      : wire 4 .signed
  u_b      : wire 4
  idx      : wire 3
  sh       : wire 2
  base_vec : wire 8

structure St02Out where
  out_reductions   : wire 6
  out_bit_xnor     : wire 4 .signed
  out_logic_eq     : wire 5
  out_lt_contagion : wire 1
  out_lt_signed    : wire 1
  out_ashr         : wire 4 .signed
  out_lshr         : wire 4 .signed
  out_carry        : wire 1
  out_sum4         : wire 4
  out_sdiv         : wire 8 .signed
  out_srem         : wire 8 .signed
  out_rep_concat   : wire 6
  out_plus_slice   : wire 3
  out_minus_slice  : wire 3
  out_patched      : reg 8

def st02_expr_signed_ctx_and_slices : Module St02In St02Out :=
  Module.mk fun inp =>
    -- [S2] 全部 6 种一元归约算子：`{&u_b, ~&u_b, |u_b, ~|u_b, ^u_b, ~^u_b}`
    let out_reductions : wire 6 :=
      assign fun t =>
        let b := inp.u_b t
        (&ᵥ b) ++ (~&ᵥ b) ++ (|ᵥ b) ++ (~|ᵥ b) ++ (^ᵥ b) ++ (~^ᵥ b)

    -- [S3] 一元取负与按位同或 `neg_sa ~^ $signed(u_b)`
    let neg_sa : wire 4 .signed := assign (fun t => -(inp.s_a t)) 4 .signed
    let out_bit_xnor : wire 4 .signed :=
      assign (fun t => (neg_sa t) ^^^~ vsigned (inp.u_b t)) 4 .signed

    -- [S4] 逻辑非/与/或及四态全等 `===` / `!==`
    let out_logic_eq : wire 5 :=
      assign fun t =>
        (!ᵥ (inp.u_b t)) ++
        ((inp.s_a t) &&ᵥ (inp.u_b t)) ++
        ((inp.s_a t) ||ᵥ (inp.u_b t)) ++
        ((inp.s_a t) ===ᵥ VVal.ofInt 4 .signed (-3)) ++
        ((inp.u_b t) !==ᵥ (0 : VVal .unsigned 4))

    -- [S5] 无符号传染陷阱对照：`s_a < u_b`（被传染为无符号比较！） vs `s_a < $signed(u_b)`（保持有符号比较！）
    let out_lt_contagion : wire 1 := assign fun t => (inp.s_a t) <ᵥ (inp.u_b t)
    let out_lt_signed    : wire 1 := assign fun t => (inp.s_a t) <ᵥ vsigned (inp.u_b t)

    -- [S6] 有符号算术右移 `s_a >>> sh`（复制符号位） vs 逻辑右移 `s_a >> sh`（高位永远补 0）
    let out_ashr : wire 4 .signed := assign (fun t => (inp.s_a t) >>>ᵥ (inp.sh t)) 4 .signed
    let out_lshr : wire 4 .signed := assign (fun t => (inp.s_a t) >>ᵥ (inp.sh t)) 4 .signed

    -- [S7] 左值拼接 5-bit 上下文三操作数加法 `assign {out_carry, out_sum4} = u_b + $unsigned(s_a) + sh[0];`
    let sum5 : wire 5 :=
      assign fun t => VVal.add3Ctx (inp.u_b t) (vunsigned (inp.s_a t)) ((inp.sh t)⟦0⟧) 5
    let out_carry : wire 1 := assign fun t => (VVal.splitHiLo 1 4 (sum5 t)).1
    let out_sum4  : wire 4 := assign fun t => (VVal.splitHiLo 1 4 (sum5 t)).2

    -- [S8] 有符号向零截断除法 `/` 与取余 `%`（利用三目选择屏蔽零除数）
    let denom_s8 : wire 8 .signed :=
      assign (fun t =>
        let sa := inp.s_a t
        (sa ==ᵥ VVal.ofInt 4 .signed 0) ?ᵥ
          VVal.ofInt 8 .signed (-3) :
          vsigned (repBit 4 (sa⟦3⟧) ++ sa)) 8 .signed
    let out_sdiv : wire 8 .signed :=
      assign (fun t => VVal.ofInt 8 .signed (-7) / (denom_s8 t)) 8 .signed
    let out_srem : wire 8 .signed :=
      assign (fun t => VVal.ofInt 8 .signed (-7) % (denom_s8 t)) 8 .signed

    -- [S9] 多比特嵌套重复拼接 `{2{u_b[1:0], 1'b1}}`
    let out_rep_concat : wire 6 :=
      assign fun t => VVal.replicate 2 (((inp.u_b t)⟦1 : 0⟧) ++ (1 : VVal .unsigned 1))

    -- [S10] 右端动态 `+:` 与 `-:` 索引部分选择
    let out_plus_slice  : wire 3 := assign fun t => (inp.base_vec t)⟦(inp.idx t) +: 3⟧
    let out_minus_slice : wire 3 := assign fun t => (inp.base_vec t)⟦(inp.idx t) -: 3⟧

    -- [S11] 组合过程块内动态 `+:` 与 `-:` 左值局部区间覆写
    let out_patched : reg 8 :=
      always_star fun t =>
        let p0 := inp.base_vec t
        let p1 := VVal.updatePlusSlice  2 p0 (inp.idx t) (0b11 : VVal .unsigned 2)
        let p2 := VVal.updateMinusSlice 2 p1 (6 : VVal .unsigned 3) ((inp.u_b t)⟦1 : 0⟧)
        p2

    { out_reductions, out_bit_xnor, out_logic_eq,
      out_lt_contagion, out_lt_signed, out_ashr, out_lshr,
      out_carry, out_sum4, out_sdiv, out_srem,
      out_rep_concat, out_plus_slice, out_minus_slice, out_patched }

/-! ### 形式化验证与 `iverilog` 向量互锁校验（零 `sorry`） -/

-- 与 `tb_syntax_tests.v` 中 `s_a = -3, u_b = 2, idx = 3, sh = 1, base = 8'b1101_0110` 精确对齐
#guard
  let inp : St02In :=
    { s_a      := Signal.const (VVal.ofInt 4 .signed (-3))
      u_b      := Signal.const 2
      idx      := Signal.const 3
      sh       := Signal.const 1
      base_vec := Signal.const 0b1101_0110 }
  let o := st02_expr_signed_ctx_and_slices.inst inp
  o.out_lt_contagion 0 == 0 &&
  o.out_lt_signed 0 == 1 &&
  o.out_ashr 0 == VVal.ofInt 4 .signed (-2) &&
  o.out_lshr 0 == VVal.ofInt 4 .signed 6 &&
  ((o.out_carry 0) ++ (o.out_sum4 0)) == (16 : VVal .unsigned 5) &&
  o.out_sdiv 0 == VVal.ofInt 8 .signed 2 &&
  o.out_srem 0 == VVal.ofInt 8 .signed (-1)

/-- 定理 1（IEEE 1364-2005 无符号传染对比定理 + 互补归约恒等式）：
    对任意负数 `s_a`（最高位为 `1`）与任意非负 `u_b`（最高位为 `0`）：
    1. `s_a < u_b` 因无符号传染**恒为假（`0`）**，而 `s_a < $signed(u_b)` **恒为真（`1`）**！
    2. 互补归约对 `(&u_b ^ ~&u_b)`、`|u_b ^ ~|u_b`、`^u_b ^ ~^u_b` 在全二值空间上恒为 `1`！ -/
theorem st02_unsigned_contagion_and_reduction_duality_spec (inp : St02In) (t : Nat)
    (h_sa2 : (inp.s_a t).isTwoState = true)
    (h_ub2 : (inp.u_b t).isTwoState = true)
    (h_neg : ((inp.s_a t)⟦3⟧) = 1)
    (h_pos : ((inp.u_b t)⟦3⟧) = 0) :
    let u := Module.instantiate "u_st02" st02_expr_signed_ctx_and_slices inp
    u.out_lt_contagion t = 0 ∧
    u.out_lt_signed t    = 1 ∧
    (((u.out_reductions t)⟦5⟧) ^^^ ((u.out_reductions t)⟦4⟧)) = 1 ∧
    (((u.out_reductions t)⟦3⟧) ^^^ ((u.out_reductions t)⟦2⟧)) = 1 ∧
    (((u.out_reductions t)⟦1⟧) ^^^ ((u.out_reductions t)⟦0⟧)) = 1 := by
  dsimp only [Module.instantiate, st02_expr_signed_ctx_and_slices, assign]
  revert h_sa2 h_ub2 h_neg h_pos
  generalize inp.s_a t = a
  generalize inp.u_b t = b
  rcases a with ⟨⟨av, ax⟩⟩
  rcases b with ⟨⟨bv, bx⟩⟩
  intro h_sa2 h_ub2 h_neg h_pos
  v05_decide

/-- 定理 2（有符号除/余零安全无 `'bx` 定理与动态 `+:` / `-:` 双重局部覆写区间正确性）：
    对全部 16 种二值 `s_a`（含 `s_a = 0`！），`out_sdiv` 与 `out_srem` 均绝不产生 `'bx`；
    且当 `idx ≤ 3`（不与高段 `[6:5]` 重叠）时，`out_patched` 同时保留 `idx +: 2` 处的 `2'b11` 与 `6 -: 2`（即 `[6:5]`）处的 `u_b[1:0]`！ -/
theorem st02_safe_sdiv_and_dual_dyn_patch_spec (inp : St02In) (t : Nat)
    (h_sa2   : (inp.s_a t).isTwoState = true)
    (h_ub2   : (inp.u_b t).isTwoState = true)
    (h_base2 : (inp.base_vec t).isTwoState = true)
    (h_idx2  : (inp.idx t).isTwoState = true)
    (h_idx_le : (inp.idx t).valOf.ule 3#3 = true) :
    let u := Module.instantiate "u_st02" st02_expr_signed_ctx_and_slices inp
    (u.out_sdiv t).isTwoState = true ∧
    (u.out_srem t).isTwoState = true ∧
    (u.out_patched t)⟦6 : 5⟧ = ((inp.u_b t)⟦1 : 0⟧) ∧
    (u.out_patched t)⟦(inp.idx t) +: 2⟧ = (0b11 : VVal .unsigned 2) := by
  dsimp only [Module.instantiate, st02_expr_signed_ctx_and_slices, assign, always_star,
              VVal.sliceHiLo, VVal.bitAt]
  revert h_sa2 h_ub2 h_base2 h_idx2 h_idx_le
  generalize inp.s_a t      = a
  generalize inp.u_b t      = b
  generalize inp.base_vec t = bv0
  generalize inp.idx t      = idx0
  rcases a    with ⟨⟨av, ax⟩⟩
  rcases b    with ⟨⟨bv, bx⟩⟩
  rcases bv0  with ⟨⟨dv, dx⟩⟩
  rcases idx0 with ⟨⟨iv, ix⟩⟩
  intro h_sa2 h_ub2 h_base2 h_idx2 h_idx_le
  v05_decide

end SyntaxTests.St02ExprSignedCtxAndSlices
