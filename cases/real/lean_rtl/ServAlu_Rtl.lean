/-
  ServAlu_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/serv_alu.v`：RISC-V 位串行/半字节串行 ALU。
-/
import ServAlu_Ports

open Verilog05

namespace ServAlu

@[simp] def aluEvalAddAndCmp (p : Params) (inp : InputPorts p) (t : Nat)
    (cmp_v : VVal .unsigned 1) (cy_v : VVal .unsigned p.W) :=
  let B : localparam := p.W - 1
  let rs1_sx    : VVal .unsigned 1 := (inp.i_rs1 t)⟦B⟧ &&& (inp.i_cmp_sig t)
  let op_b_sx   : VVal .unsigned 1 := (inp.i_op_b t)⟦B⟧ &&& (inp.i_cmp_sig t)
  let add_b     : VVal .unsigned p.W := (inp.i_op_b t) ^^^ repBit p.W (inp.i_sub t)
  let sum_ext   : VVal .unsigned (1 + p.W) := VVal.add3Ctx (inp.i_rs1 t) add_b cy_v (1 + p.W)
  let (add_cy, result_add) := VVal.splitHiLo 1 p.W sum_ext
  let result_lt : VVal .unsigned 1 := rs1_sx + (~~~op_b_sx) + add_cy
  let result_eq : VVal .unsigned 1 := (!ᵥ (|ᵥ result_add)) &&& (cmp_v ||| (inp.i_cnt0 t))
  let o_cmp     : VVal .unsigned 1 := (inp.i_cmp_eq t) ?ᵥ result_eq : result_lt
  (add_cy, result_add, o_cmp)

@[simp] def aluSeqNext (p : Params) (inp : InputPorts p) (t : Nat)
    (prev : VVal .unsigned 1 × VVal .unsigned p.W) : VVal .unsigned 1 × VVal .unsigned p.W :=
  let (add_cy_t, _, o_cmp_t) := aluEvalAddAndCmp p inp t prev.1 prev.2
  let cy_bit0     : VVal .unsigned 1 := (inp.i_en t) ?ᵥ add_cy_t : (inp.i_sub t)
  let next_add_cy : VVal .unsigned p.W := VVal.updateBit 0 (0 : VVal .unsigned p.W) cy_bit0
  let next_cmp_r  : VVal .unsigned 1 := (inp.i_en t) ?ᵥ o_cmp_t : prev.1
  (next_cmp_r, next_add_cy)

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let seq_regs : Signal (VVal .unsigned 1 × VVal .unsigned p.W) :=
      always_posedge (aluSeqNext p inp)
    let cmp_r    : reg 1   := fun t => (seq_regs t).1
    let add_cy_r : reg p.W := fun t => (seq_regs t).2

    let result_add : wire p.W :=
      assign (fun t => (aluEvalAddAndCmp p inp t (cmp_r t) (add_cy_r t)).2.1)
    let o_cmp : wire 1 :=
      assign (fun t => (aluEvalAddAndCmp p inp t (cmp_r t) (add_cy_r t)).2.2)

    let result_bool : wire p.W :=
      assign fun t =>
        (((inp.i_rs1 t) ^^^ (inp.i_op_b t)) &&& (~~~(repBit p.W ((inp.i_bool_op t)⟦0⟧)))) |||
        ((repBit p.W ((inp.i_bool_op t)⟦1⟧)) &&& (inp.i_op_b t) &&& (inp.i_rs1 t))

    let result_slt : wire p.W :=
      assign (fun t => cmp_r t &&& inp.i_cnt0 t) p.W .unsigned

    let o_rd : wire p.W :=
      assign fun t =>
        (inp.i_buf t) |||
        (repBit p.W ((inp.i_rd_sel t)⟦0⟧) &&& (result_add t)) |||
        (repBit p.W ((inp.i_rd_sel t)⟦1⟧) &&& (result_slt t)) |||
        (repBit p.W ((inp.i_rd_sel t)⟦2⟧) &&& (result_bool t))

    { o_cmp, o_rd }

end ServAlu
