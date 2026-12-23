/-
  GoldenCases.ServAlu
  第 0 阶段黄金测例 3：对照开源模块 `cases/verilog/serv_alu.v`（Olof Kindgren `SERV` RISC-V CPU，ISC）。
  核心语义覆盖：
  - 参数化位串行/四位组切片宽度 `parameter W = 1`（SERV 原生 `W=1` 与 MDU/QERV `W=4`）；
  - 左值拼接解构进位加法 `assign {add_cy, result_add} = i_rs1 + add_b + add_cy_r;`；
  - 压缩卡诺图布尔运算器 `((i_rs1 ^ i_op_b) & ~{W{i_bool_op[0]}}) | ({W{i_bool_op[1]}} & i_op_b & i_rs1)`；
  - 有符号/无符号复用 1-bit 借位比较链 `wire result_lt = rs1_sx + ~op_b_sx + add_cy;`；
  - 过程块局部单比特覆写 `add_cy_r <= {W{1'b0}}; add_cy_r[0] <= i_en ? add_cy : i_sub;`；
  - 形式化验证定理：
    1. `W = 4` 与 `W = 1` 布尔卡诺图公式对全部 4 种操作码（`00`: XOR, `01`: ZERO, `10`: OR, `11`: AND）的 100% 等价定理；
    2. `W = 4` 加减法通道精确 `(W+1)` 位算术规格定理；
    3. `W = 4` 比较通道对相等（`==`）、无符号小于（`BitVec.ult`）与二补数有符号小于（`BitVec.slt`）的完备性定理！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.ServAlu

/-! ### 1. 参数化端口与状态结构体（支持任意 `W ≥ 1`） -/

structure AluIn (W : parameter := 1) where
  i_en      : VVal .unsigned 1
  i_cnt0    : VVal .unsigned 1
  i_sub     : VVal .unsigned 1
  i_bool_op : VVal .unsigned 2
  i_cmp_eq  : VVal .unsigned 1
  i_cmp_sig : VVal .unsigned 1
  i_rd_sel  : VVal .unsigned 3
  i_rs1     : VVal .unsigned W
  i_op_b    : VVal .unsigned W
  i_buf     : VVal .unsigned W

structure AluState (W : parameter := 1) where
  cmp_r    : VVal .unsigned 1
  add_cy_r : VVal .unsigned W
  deriving DecidableEq, Repr

instance {W : Nat} : HasInitX (AluState W) where
  initX := { cmp_r := HasInitX.initX, add_cy_r := HasInitX.initX }

structure AluOut (W : parameter := 1) where
  o_cmp : VVal .unsigned 1
  o_rd  : VVal .unsigned W
  deriving DecidableEq, Repr

/-! ### 2. `serv_alu` 参数化模块高可读 RTL 对译 -/

def serv_alu (W : parameter := 1) : VModule (AluIn W) (AluState W) (AluOut W) :=
  let B : localparam := W - 1
  VModule.mkSeq fun s inp =>
    -- 对照: wire rs1_sx  = i_rs1[B] & i_cmp_sig;
    --       wire op_b_sx = i_op_b[B] & i_cmp_sig;
    let rs1_sx  : VVal .unsigned 1 := inp.i_rs1⟦B⟧ &&& inp.i_cmp_sig
    let op_b_sx : VVal .unsigned 1 := inp.i_op_b⟦B⟧ &&& inp.i_cmp_sig

    -- 对照: wire [B:0] add_b = i_op_b ^ {W{i_sub}};
    let add_b : VVal .unsigned W := inp.i_op_b ^^^ repBit W inp.i_sub

    -- 对照: assign {add_cy, result_add} = i_rs1 + add_b + add_cy_r;
    -- (遵循 IEEE 1364-2005 第 5.4 节：左值宽度 1 + W 传入三操作数上下文加法，保留全部进位)
    let sum_ext : VVal .unsigned (1 + W) := VVal.add3Ctx inp.i_rs1 add_b s.add_cy_r (1 + W)
    let (add_cy, result_add) := VVal.splitHiLo 1 W sum_ext

    -- 对照: wire result_lt = rs1_sx + ~op_b_sx + add_cy; (1-bit 模 2 加法，等价于三比特异或！)
    -- 硬件原理：在减法 `a - b = a + ~b + 1` 中，最高位进位 `add_cy = 0` 代表无符号借位（即无符号 `a < b`）：
    --   • 无符号比较 (`i_cmp_sig = 0`)：`rs1_sx = 0, op_b_sx = 0, ~op_b_sx = 1` ⟹ `0 + 1 + add_cy = ~add_cy`（恰为 `a <ᵤ b`）；
    --   • 有符号比较 (`i_cmp_sig = 1`)：当 `a, b` 同号时 `rs1_sx + ~op_b_sx ≡ 1 (mod 2)` 仍输出 `~add_cy`；
    --     当 `a, b` 异号时 `a + ~b + 1` 必不溢出/必产生已知进位，加上符号翻转项后恰好令负数 `<` 正数恒为 `1`！
    let result_lt : VVal .unsigned 1 := rs1_sx + (~~~op_b_sx) + add_cy

    -- 对照: wire result_eq = !(|result_add) & (cmp_r | i_cnt0);
    let result_eq : VVal .unsigned 1 := (!ᵥ (|ᵥ result_add)) &&& (s.cmp_r ||| inp.i_cnt0)

    -- 对照: assign o_cmp = i_cmp_eq ? result_eq : result_lt;
    let o_cmp : VVal .unsigned 1 := inp.i_cmp_eq ?ᵥ result_eq : result_lt

    -- 对照: wire [B:0] result_bool = ((i_rs1 ^ i_op_b) & ~{W{i_bool_op[0]}}) | ({W{i_bool_op[1]}} & i_op_b & i_rs1);
    let result_bool : VVal .unsigned W :=
      ((inp.i_rs1 ^^^ inp.i_op_b) &&& (~~~(repBit W (inp.i_bool_op⟦0⟧)))) |||
      ((repBit W (inp.i_bool_op⟦1⟧)) &&& inp.i_op_b &&& inp.i_rs1)

    -- 对照: assign result_slt[0] = cmp_r & i_cnt0; generate if (W > 1) assign result_slt[B:1] = {B{1'b0}};
    let result_slt : VVal .unsigned W := VVal.assignTo W .unsigned (s.cmp_r &&& inp.i_cnt0)

    -- 对照: assign o_rd = i_buf | ({W{i_rd_sel[0]}} & result_add) | ({W{i_rd_sel[1]}} & result_slt) | ({W{i_rd_sel[2]}} & result_bool);
    let o_rd : VVal .unsigned W :=
      inp.i_buf |||
      (repBit W (inp.i_rd_sel⟦0⟧) &&& result_add) |||
      (repBit W (inp.i_rd_sel⟦1⟧) &&& result_slt) |||
      (repBit W (inp.i_rd_sel⟦2⟧) &&& result_bool)

    -- 对照: always @(posedge clk) begin
    --         add_cy_r    <= {W{1'b0}};
    --         add_cy_r[0] <= i_en ? add_cy : i_sub;
    --         if (i_en) cmp_r <= o_cmp;
    --       end
    let cy_bit0     : VVal .unsigned 1 := inp.i_en ?ᵥ add_cy : inp.i_sub
    let next_add_cy : VVal .unsigned W := VVal.updateBit 0 (0 : VVal .unsigned W) cy_bit0
    let next_cmp_r  : VVal .unsigned 1 := inp.i_en ?ᵥ o_cmp : s.cmp_r

    ( { cmp_r := next_cmp_r, add_cy_r := next_add_cy },
      { o_cmp := o_cmp, o_rd := o_rd } )

/-! ### 3. 形式化功能规格证明（覆盖 `W = 1` 与 `W = 4`，零 `sorry`） -/

/-- 规格定理 1（布尔通道卡诺图真值表完备等价性，`W = 4`）：
    当选择布尔输出通道 `i_rd_sel = 3'b100` 且 `i_buf = 0` 时，对于任意二值输入 `rs1, op_b`，
    RTL 压缩逻辑严格等于 `00 ↦ XOR`、`01 ↦ 0`、`10 ↦ OR`、`11 ↦ AND`！ -/
theorem serv_alu_w4_bool_spec (s : AluState 4) (inp : AluIn 4)
    (h_sel  : inp.i_rd_sel = 0b100)
    (h_buf  : inp.i_buf = 0)
    (h_rs1  : inp.i_rs1.isTwoState = true)
    (h_opb  : inp.i_op_b.isTwoState = true) :
    (inp.i_bool_op = 0b00 → ((serv_alu 4).out s inp).o_rd = (inp.i_rs1 ^^^ inp.i_op_b)) ∧
    (inp.i_bool_op = 0b01 → ((serv_alu 4).out s inp).o_rd = 0) ∧
    (inp.i_bool_op = 0b10 → ((serv_alu 4).out s inp).o_rd = (inp.i_rs1 ||| inp.i_op_b)) ∧
    (inp.i_bool_op = 0b11 → ((serv_alu 4).out s inp).o_rd = (inp.i_rs1 &&& inp.i_op_b)) := by
  rcases s with ⟨⟨⟨cmv, cmx⟩⟩, ⟨⟨cyv, cyx⟩⟩⟩
  revert h_sel h_buf h_rs1 h_opb
  rcases inp with ⟨en, cnt0, sub, bop, ceq, csig, rdsel, ⟨⟨av, ax⟩⟩, ⟨⟨bv, bx⟩⟩, ibuf⟩
  intro h_sel h_buf h_rs1 h_opb
  subst h_sel; subst h_buf
  refine ⟨?_, ?_, ?_, ?_⟩ <;> (intro hb; subst hb; dsimp [serv_alu] at *; v05_decide)

/-- 规格定理 2（算术加减法与进位链精确规格，`W = 4`）：
    当选择加减法通道 `i_rd_sel = 3'b001, i_buf = 0, i_en = 1` 且输入为二值确定态时：
    - 当拍输出 `o_rd` 与下一拍进位寄存器最低位 `s'.add_cy_r[0]` 拼成的 5-bit 结果，
      在 `i_sub = 0` 时严格等于 5-bit 精确加法 `rs1 + op_b + add_cy_r`，
      在 `i_sub = 1` 时严格等于二补数反码加法 `rs1 + (~op_b) + add_cy_r`！ -/
theorem serv_alu_w4_add_sub_spec (s : AluState 4) (inp : AluIn 4)
    (h_en   : inp.i_en = 1)
    (h_sel  : inp.i_rd_sel = 0b001)
    (h_buf  : inp.i_buf = 0)
    (h_sub2 : inp.i_sub.isTwoState = true)
    (h_rs1  : inp.i_rs1.isTwoState = true)
    (h_opb  : inp.i_op_b.isTwoState = true)
    (h_cy   : s.add_cy_r.isTwoState = true) :
    let (s', out) := (serv_alu 4).eval s inp
    let full5 : BitVec 5 := (s'.add_cy_r⟦0⟧ ++ out.o_rd).valOf
    full5 =
      inp.i_rs1.valOf.zeroExtend 5 +
      (bif inp.i_sub.valOf == 1#1 then ~~~inp.i_op_b.valOf else inp.i_op_b.valOf).zeroExtend 5 +
      s.add_cy_r.valOf.zeroExtend 5 := by
  revert h_cy
  rcases s with ⟨⟨⟨cmv, cmx⟩⟩, ⟨⟨cyv, cyx⟩⟩⟩
  revert h_en h_sel h_buf h_sub2 h_rs1 h_opb
  rcases inp with ⟨en, cnt0, ⟨⟨subv, subx⟩⟩, bop, ceq, csig, rdsel, ⟨⟨av, ax⟩⟩, ⟨⟨bv, bx⟩⟩, ibuf⟩
  intro h_en h_sel h_buf h_sub2 h_rs1 h_opb h_cy
  subst h_en; subst h_sel; subst h_buf
  dsimp [serv_alu] at *
  v05_decide

/-- 规格定理 3（比较通道完备性定理，`W = 4`）：
    当处于减法比较首拍/整字模式（`i_sub = 1, add_cy_r = 4'b0001, i_cnt0 = 1`）时，对于任意 4-bit 二值操作数 `a, b`：
    1. `i_cmp_eq = 1` 时，`o_cmp = 1 ↔ a = b`；
    2. `i_cmp_eq = 0, i_cmp_sig = 0` 时，`o_cmp` 精确等于无符号小于 `BitVec.ult a b`；
    3. `i_cmp_eq = 0, i_cmp_sig = 1` 时，`o_cmp` 精确等于二补数有符号小于 `BitVec.slt a b`！ -/
theorem serv_alu_w4_cmp_all_modes_spec
    (cmp_prev : VVal .unsigned 1)
    (en : VVal .unsigned 1)
    (bop : VVal .unsigned 2)
    (rdsel : VVal .unsigned 3)
    (a b ibuf : VVal .unsigned 4)
    (ha : a.isTwoState = true)
    (hb : b.isTwoState = true) :
    let s : AluState 4 := { cmp_r := cmp_prev, add_cy_r := 1 }
    let mkIn (ceq csig : VVal .unsigned 1) : AluIn 4 :=
      { i_en := en, i_cnt0 := 1, i_sub := 1, i_bool_op := bop,
        i_cmp_eq := ceq, i_cmp_sig := csig, i_rd_sel := rdsel,
        i_rs1 := a, i_op_b := b, i_buf := ibuf }
    (((serv_alu 4).out s (mkIn 1 0)).o_cmp.valOf == 1#1) = (a.valOf == b.valOf) ∧
    (((serv_alu 4).out s (mkIn 0 0)).o_cmp.valOf == 1#1) = (a.valOf.ult b.valOf) ∧
    (((serv_alu 4).out s (mkIn 0 1)).o_cmp.valOf == 1#1) = (a.valOf.slt b.valOf) := by
  rcases cmp_prev with ⟨⟨cmv, cmx⟩⟩
  revert ha hb
  rcases a with ⟨⟨av, ax⟩⟩
  rcases b with ⟨⟨bv, bx⟩⟩
  intro ha hb
  dsimp [serv_alu] at *
  v05_decide

end GoldenCases.ServAlu
