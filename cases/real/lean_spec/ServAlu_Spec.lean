/-
  ServAlu_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import ServAlu_Ports

open Verilog05

namespace ServAlu

/-- SERV 支持的官方串行切片位宽（`W = 1` 单比特串行或 `W = 4` 半字节串行）。 -/
def valid_params (p : Params) : Prop :=
  p.W = 1 ∨ p.W = 4

def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格：
    1. 布尔通道完备性：当 `i_rd_sel = 3'b100` 且 `i_buf = 0` 时，4 种 `i_bool_op` 精确计算 XOR / ZERO / OR / AND；
    2. 预装借位两拍比较协议：第 `t` 拍预置减法借位（`i_en = 0, i_sub = 1`），第 `t + 1` 拍（`i_cnt0 = 1, i_sub = 1`）
       `o_cmp` 精确输出相等（`==`）、无符号小于（`ult`）与二补数有符号小于（`slt`）。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  (∀ (t : Nat),
    inp.i_rd_sel t = 0b100 →
    inp.i_buf t = 0 →
    (inp.i_rs1 t).isTwoState = true →
    (inp.i_op_b t).isTwoState = true →
    (inp.i_bool_op t = 0b00 → out.o_rd t = ((inp.i_rs1 t) ^^^ (inp.i_op_b t))) ∧
    (inp.i_bool_op t = 0b01 → out.o_rd t = 0) ∧
    (inp.i_bool_op t = 0b10 → out.o_rd t = ((inp.i_rs1 t) ||| (inp.i_op_b t))) ∧
    (inp.i_bool_op t = 0b11 → out.o_rd t = ((inp.i_rs1 t) &&& (inp.i_op_b t)))) ∧
  (∀ (t : Nat),
    inp.i_en t = 0 →
    inp.i_sub t = 1 →
    inp.i_cnt0 (t + 1) = 1 →
    inp.i_sub (t + 1) = 1 →
    (inp.i_rs1 (t + 1)).isTwoState = true →
    (inp.i_op_b (t + 1)).isTwoState = true →
    let a := (inp.i_rs1 (t + 1)).valOf
    let b := (inp.i_op_b (t + 1)).valOf
    (inp.i_cmp_eq (t + 1) = 1 → ((out.o_cmp (t + 1)).valOf == 1#1) = (a == b)) ∧
    (inp.i_cmp_eq (t + 1) = 0 → inp.i_cmp_sig (t + 1) = 0 → ((out.o_cmp (t + 1)).valOf == 1#1) = a.ult b) ∧
    (inp.i_cmp_eq (t + 1) = 0 → inp.i_cmp_sig (t + 1) = 1 → ((out.o_cmp (t + 1)).valOf == 1#1) = a.slt b))

end ServAlu
