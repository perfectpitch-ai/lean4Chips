/-
  ServBufreg_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/serv_bufreg.v`：访存地址计算与串行/半字节移位缓冲寄存器。
-/
import ServBufreg_Ports

open Verilog05

namespace ServBufreg

@[simp] def bufregSerialAdd (p : Params) (inp : InputPorts p) (t : Nat)
    (c_r_v : VVal .unsigned p.W) : VVal .unsigned 1 × VVal .unsigned p.W :=
  let clr_lsb0 : VVal .unsigned 1 := (inp.i_cnt0 t) &&& (inp.i_clr_lsb t)
  let clr_lsb  : VVal .unsigned p.W := VVal.assignTo p.W .unsigned clr_lsb0
  let term1 : VVal .unsigned (1 + p.W) :=
    (0 : VVal .unsigned 1) ++ ((inp.i_rs1 t) &&& repBit p.W (inp.i_rs1_en t))
  let term2 : VVal .unsigned (1 + p.W) :=
    (0 : VVal .unsigned 1) ++ ((inp.i_imm t) &&& repBit p.W (inp.i_imm_en t) &&& (~~~clr_lsb))
  let sumW1 : VVal .unsigned (1 + p.W) := VVal.add3Ctx term1 term2 c_r_v (1 + p.W)
  VVal.splitHiLo 1 p.W sumW1

@[simp] def bufregCrNext (p : Params) (inp : InputPorts p) (t : Nat)
    (prev_cr : VVal .unsigned p.W) : VVal .unsigned p.W :=
  let (c_t, _) := bufregSerialAdd p inp t prev_cr
  VVal.updateBit 0 (0 : VVal .unsigned p.W) (c_t &&& (inp.i_en t))

@[simp] def bufregW4Next {p : Params} (h4 : p.W = 4) (inp : InputPorts p) (q : wire p.W) (t : Nat)
    (prev : VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3) :
    VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3 :=
  let q4 : VVal .unsigned 4 := VVal.castWidth h4 (q t)
  let next_lsb : VVal .unsigned 2 :=
    (inp.i_en t) ?ᵥ ((inp.i_cnt0 t) ?ᵥ q4⟦1 : 0⟧ : prev.2.1) : prev.2.1
  let fill4 : VVal .unsigned 4 :=
    (inp.i_init t) ?ᵥ q4 : repBit 4 ((inp.i_sh_signed t) &&& (prev.1⟦31⟧))
  let next_data : VVal .unsigned 32 :=
    (inp.i_en t) ?ᵥ (fill4 ++ prev.1⟦31 : 4⟧) : prev.1
  let next_tail : VVal .unsigned 3 :=
    (inp.i_en t) ?ᵥ (prev.1⟦3 : 1⟧ &&& repBit 3 (~~~(inp.i_cnt_done t))) : prev.2.2
  (next_data, next_lsb, next_tail)

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let c_r : reg p.W := always_posedge (bufregCrNext p inp)
    let q   : wire p.W := assign (fun t => (bufregSerialAdd p inp t (c_r t)).2)

    if h1 : p.W = 1 then
      let data : reg 32 :=
        always_posedge fun t prev_data =>
          let q1 : VVal .unsigned 1 := VVal.castWidth h1 (q t)
          let fill_hi    : VVal .unsigned 1  := (inp.i_init t) ?ᵥ q1 : ((prev_data⟦31⟧) &&& (inp.i_sh_signed t))
          let hi_shifted : VVal .unsigned 30 := fill_hi ++ prev_data⟦31 : 3⟧
          let after_hi   : VVal .unsigned 32 := (inp.i_en t) ?ᵥ VVal.updateHiLo 31 2 prev_data hi_shifted : prev_data
          let lo_en      : VVal .unsigned 1  := (inp.i_init t) ?ᵥ ((inp.i_cnt0 t) ||| (inp.i_cnt1 t)) : (inp.i_en t)
          let fill_lo    : VVal .unsigned 1  := (inp.i_init t) ?ᵥ q1 : prev_data⟦2⟧
          let lo_shifted : VVal .unsigned 2  := fill_lo ++ prev_data⟦1⟧
          lo_en ?ᵥ VVal.updateHiLo 1 0 after_hi lo_shifted : after_hi

      let o_lsb : wire 2 :=
        assign (fun t => (p.MDU &&& (inp.i_mdu_op t)) ?ᵥ (0 : VVal .unsigned 2) : (data t)⟦1 : 0⟧)
      let o_q : wire p.W :=
        assign (fun t => VVal.castWidth h1.symm (((data t)⟦0⟧) &&& (inp.i_en t)))
      let o_dbus_adr : wire 32 :=
        assign (fun t => (data t)⟦31 : 2⟧ ++ (0 : VVal .unsigned 2))
      let o_ext_rs1 : wire 32 :=
        assign data
      { o_lsb, o_q, o_dbus_adr, o_ext_rs1 }

    else if h4 : p.W = 4 then
      let w4_regs : Signal (VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3) :=
        always_posedge (bufregW4Next h4 inp q)
      let data      : reg 32 := fun t => (w4_regs t).1
      let lsb       : reg 2  := fun t => (w4_regs t).2.1
      let data_tail : reg 3  := fun t => (w4_regs t).2.2

      let shift_amount : wire 3 :=
        assign fun t =>
          let sh_low2 : VVal .unsigned 2 := (inp.i_shamt t)⟦1 : 0⟧
          (!ᵥ (inp.i_shift_op t)) ?ᵥ (3 : VVal .unsigned 3) :
            ((inp.i_right_shift_op t) ?ᵥ ((3 : VVal .unsigned 3) + ((0 : VVal .unsigned 1) ++ sh_low2)) :
              ((0 : VVal .unsigned 1) ++ (~~~sh_low2)))

      let muxdata : wire 10 := assign (fun t => (data t)⟦6 : 0⟧ ++ (data_tail t))
      let muxout  : wire 4  := assign (fun t => (muxdata t)⟦((0 : VVal .unsigned 1) ++ (shift_amount t)) +: 4⟧)

      let o_lsb : wire 2 :=
        assign (fun t => (p.MDU &&& (inp.i_mdu_op t)) ?ᵥ (0 : VVal .unsigned 2) : (lsb t))
      let o_q : wire p.W :=
        assign (fun t => VVal.castWidth h4.symm ((inp.i_en t) ?ᵥ (muxout t) : (0 : VVal .unsigned 4)))
      let o_dbus_adr : wire 32 :=
        assign (fun t => (data t)⟦31 : 2⟧ ++ (0 : VVal .unsigned 2))
      let o_ext_rs1 : wire 32 :=
        assign data
      { o_lsb, o_q, o_dbus_adr, o_ext_rs1 }

    else
      { o_lsb      := Signal.const 0
        o_q        := Signal.const 0
        o_dbus_adr := Signal.const 0
        o_ext_rs1  := Signal.const 0 }

end ServBufreg
