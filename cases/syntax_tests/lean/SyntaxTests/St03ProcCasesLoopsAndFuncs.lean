/-
  SyntaxTests.St03ProcCasesLoopsAndFuncs
  极端语法测试模块 03：对照 `cases/syntax_tests/verilog/st03_proc_cases_loops_and_funcs.v`
  覆盖要点：
  - [S1] 组合控制、四态通配模式与有符号限幅端口束
  - [S2] 编译期常量 `function integer tri_sum` 在 `localparam TRI_CONST = tri_sum(4)` 中的静态求值
  - [S3] 传统风格纯组合 `function [3:0] gray4`（二进制转格雷码）
  - [S4] Verilog-2001/2005 ANSI `function automatic signed [7:0] clip_s8` 有符号饱和限幅
  - [S5] 显式敏感列表过程块、命名块局部变量、连续阻塞赋值覆盖链（SSA）与前置默认值防 Latch 非完备 `case`
  - [S6] 重叠优先级 `vcasez`（含 `?`/`z`）与双侧通配 `vcasex`（含 `x`/`?`）
  - [S7] 递减步进 `vfor`（`i = 6; i >= 0; i = i - 2`）与有界 `vrepeat 3` 循环折叠
-/
import Verilog05.Prelude

open Verilog05

namespace SyntaxTests.St03ProcCasesLoopsAndFuncs

-- [S1] 原名信号端口定义
structure St03In where
  op      : wire 2
  din     : wire 8
  mask    : wire 8
  pat_sel : wire 4
  raw_s8  : wire 8 .signed

structure St03Out where
  out_ssa_case    : reg 8
  out_casez_tag   : reg 4
  out_casex_tag   : reg 4
  out_even_bits   : reg 4
  out_repeat_fold : reg 8
  out_clipped     : wire 8 .signed

-- [S2] 编译期常量函数 `tri_sum(n) = 1 + 2 + ... + n` 与 `localparam TRI_CONST = tri_sum(4) = 10`
@[simp] def tri_sum : Nat → Nat
  | 0     => 0
  | k + 1 => tri_sum k + (k + 1)

@[simp] def TRI_CONST : localparam (VVal .unsigned 8) := OfNat.ofNat (tri_sum 4)

-- [S3] 传统风格纯函数 `gray4(b) = b ^ (b >> 1)`
@[simp] def gray4 (b : VVal .unsigned 4) : VVal .unsigned 4 :=
  b ^^^ (b >>ᵥ (1 : VVal .unsigned 1))

-- [S4] ANSI `function automatic signed [7:0] clip_s8`
@[simp] def clip_s8 (x lo hi : VVal .signed 8) : VVal .signed 8 :=
  (x <ᵥ lo) ?ᵥ lo : ((x >ᵥ hi) ?ᵥ hi : x)

def st03_proc_cases_loops_and_funcs : Module St03In St03Out :=
  Module.mk fun inp =>
    let out_clipped : wire 8 .signed :=
      assign (fun t => clip_s8 (inp.raw_s8 t) (VVal.ofInt 8 .signed (-32)) (VVal.ofInt 8 .signed 32)) 8 .signed

    -- [S5] 命名块 `blk_ssa`：阻塞赋值顺序覆盖链（SSA 规约）+ 前置默认值无 Latch `case (op)`
    let out_ssa_case : reg 8 :=
      always_star fun t =>
        let tmp0 : VVal .unsigned 8 := inp.din t
        let tmp1 : VVal .unsigned 8 := tmp0 ^^^ (inp.mask t)
        let tmp2 : VVal .unsigned 8 := VVal.updateHiLo 3 0 tmp1 (gray4 (tmp1⟦7 : 4⟧))
        let pre_default : VVal .unsigned 8 := tmp2 + TRI_CONST
        vcase (inp.op t)
          [ ((0b00 : VVal .unsigned 2), tmp2),
            ((0b01 : VVal .unsigned 2), (tmp2⟦3 : 0⟧) ++ (tmp2⟦7 : 4⟧)),
            ((0b10 : VVal .unsigned 2), ~~~tmp2) ]
          pre_default

    -- [S6] 重叠优先级 `casez`（仅 `z/?` 通配）与 `casex`（`x/z/?` 均通配）对比块
    let case_pair : Signal (VVal .unsigned 4 × VVal .unsigned 4) :=
      always_star fun t =>
        let cz :=
          vcasez (inp.pat_sel t)
            [ (VVal.ofBinStr 4 "1???", (0xA : VVal .unsigned 4)),
              (VVal.ofBinStr 4 "01z?", (0xB : VVal .unsigned 4)),
              (VVal.ofBinStr 4 "001?", (0xC : VVal .unsigned 4)) ]
            (0x0 : VVal .unsigned 4)
        let cx :=
          vcasex (inp.pat_sel t)
            [ (VVal.ofBinStr 4 "1x0?", (0xD : VVal .unsigned 4)),
              (VVal.ofBinStr 4 "01??", (0xE : VVal .unsigned 4)) ]
            (0xF : VVal .unsigned 4)
        (cz, cx)
    let out_casez_tag : reg 4 := fun t => (case_pair t).1
    let out_casex_tag : reg 4 := fun t => (case_pair t).2

    -- [S7] 递减步进 `for (i = 6; i >= 0; i = i - 2)`（共 4 次迭代）与 `repeat (3)` 旋转异或折叠
    let loop_pair : Signal (VVal .unsigned 4 × VVal .unsigned 8) :=
      always_star fun t =>
        let even_bits : VVal .unsigned 4 :=
          vfor 4 (0 : VVal .unsigned 4)
            (fun (i : integer) (acc : VVal .unsigned 4) =>
              VVal.updateDynBit acc (i / VVal.ofInt 32 .signed 2) ((inp.din t).bit i))
            6 (-2)
        let rep_acc : VVal .unsigned 8 :=
          vrepeat 3 (inp.din t) fun acc =>
            ((acc⟦6 : 0⟧) ++ (acc⟦7⟧)) ^^^ (0x1B : VVal .unsigned 8)
        (even_bits, rep_acc)
    let out_even_bits   : reg 4 := fun t => (loop_pair t).1
    let out_repeat_fold : reg 8 := fun t => (loop_pair t).2

    { out_ssa_case, out_casez_tag, out_casex_tag, out_even_bits, out_repeat_fold, out_clipped }

/-! ### 形式化验证与 `iverilog` 向量互锁校验（零 `sorry`） -/

-- 与 `tb_syntax_tests.v` 中四态通配输入 `pat_sel = 4'b1x01` 及 `raw_s8 = -90` 逐项互锁验证
#guard
  let inp : St03In :=
    { op      := Signal.const 0b11
      din     := Signal.const 0xA4
      mask    := Signal.const 0x0F
      pat_sel := Signal.const (VVal.ofBinStr 4 "1x01")
      raw_s8  := Signal.const (VVal.ofInt 8 .signed (-90)) }
  let o := st03_proc_cases_loops_and_funcs.inst inp
  o.out_casez_tag 0 == 0xA &&
  o.out_casex_tag 0 == 0xD &&
  o.out_clipped 0 == VVal.ofInt 8 .signed (-32)

/-- 定理 1（`clip_s8` 有符号饱和限幅区间不变量 + 递减步进 `for` 循环精确抽取偶数位规格）：
    对任意二值输入 `raw_s8` 与 `din`：
    1. `-32 ≤ out_clipped ≤ 32` 在有符号二补数意义下恒成立；
    2. `out_even_bits` 精确等于 `{din[6], din[4], din[2], din[0]}`！ -/
theorem st03_clip_bounds_and_stepped_for_spec (inp : St03In) (t : Nat)
    (h_raw2 : (inp.raw_s8 t).isTwoState = true) :
    let u := Module.instantiate "u_st03" st03_proc_cases_loops_and_funcs inp
    (-32#8).sle (u.out_clipped t).valOf = true ∧
    (u.out_clipped t).valOf.sle 32#8 = true ∧
    u.out_even_bits t = (((inp.din t)⟦6⟧) ++ ((inp.din t)⟦4⟧) ++ ((inp.din t)⟦2⟧) ++ ((inp.din t)⟦0⟧)) := by
  dsimp only [Module.instantiate, st03_proc_cases_loops_and_funcs, assign, always_star]
  revert h_raw2
  generalize inp.raw_s8 t = r
  generalize inp.din t    = d
  rcases r with ⟨⟨rv, rx⟩⟩
  rcases d with ⟨⟨dv, dx⟩⟩
  intro h_raw2
  v05_decide

/-- 定理 2（`casez` 与 `casex` 对四态未知位 `'bx` 的本质语义差异证明）：
    当输入选择器为 `4'b01x0`（第 1 位为 `'bx`）时：
    - `casez` 的模式 `4'b01z?` 仅放行 `z/?` 位，吗？不：`z` 在模式侧也是通配符，故 `4'b01z?` 匹配任意第 1 位（包括 `'bx`）输出 `4'hB`；
    - 而对输入 `4'b0x10`（第 2 位为 `'bx`）：`casez` 中 `4'b01z?` 的第 2 位是确定 `1`（不与 `'bx` 匹配！）故落入 `default = 4'h0`；
      相反 `casex` 将输入选择器中的 `'bx` 也视作通配符，直接命中 `4'b01??` 输出 `4'hE`！ -/
theorem st03_casez_vs_casex_on_x_input_spec (inp : St03In) (t : Nat)
    (h_pat : inp.pat_sel t = VVal.ofBinStr 4 "0x10") :
    let u := Module.instantiate "u_st03" st03_proc_cases_loops_and_funcs inp
    u.out_casez_tag t = 0x0 ∧
    u.out_casex_tag t = 0xE := by
  have hp_in  : VVal.ofBinStr 4 "0x10" = ⟨{ val := 0b0010#4, xz := 0b0100#4 }⟩ := rfl
  have hp_cz1 : VVal.ofBinStr 4 "1???" = ⟨{ val := 0b1111#4, xz := 0b0111#4 }⟩ := rfl
  have hp_cz2 : VVal.ofBinStr 4 "01z?" = ⟨{ val := 0b0111#4, xz := 0b0011#4 }⟩ := rfl
  have hp_cz3 : VVal.ofBinStr 4 "001?" = ⟨{ val := 0b0011#4, xz := 0b0001#4 }⟩ := rfl
  have hp_cx1 : VVal.ofBinStr 4 "1x0?" = ⟨{ val := 0b1001#4, xz := 0b0101#4 }⟩ := rfl
  have hp_cx2 : VVal.ofBinStr 4 "01??" = ⟨{ val := 0b0111#4, xz := 0b0011#4 }⟩ := rfl
  dsimp only [Module.instantiate, st03_proc_cases_loops_and_funcs, always_star]
  rw [h_pat, hp_in, hp_cz1, hp_cz2, hp_cz3, hp_cx1, hp_cx2]
  v05_decide

end SyntaxTests.St03ProcCasesLoopsAndFuncs
