/-
  ServCsr_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/serv_csr.v`：RISC-V 机器态特权 CSR 控制状态寄存器单元。
-/
import ServCsr_Ports

open Verilog05

namespace ServCsr

structure CsrState where
  o_new_irq    : VVal .unsigned 1
  mstatus_mie  : VVal .unsigned 1
  mstatus_mpie : VVal .unsigned 1
  mie_mtie     : VVal .unsigned 1
  mcause31     : VVal .unsigned 1
  mcause3_0    : VVal .unsigned 4
  timer_irq_r  : VVal .unsigned 1
  deriving DecidableEq, Repr

instance : HasInitX CsrState where
  initX :=
    { o_new_irq    := HasInitX.initX
      mstatus_mie  := HasInitX.initX
      mstatus_mpie := HasInitX.initX
      mie_mtie     := HasInitX.initX
      mcause31     := HasInitX.initX
      mcause3_0    := HasInitX.initX
      timer_irq_r  := HasInitX.initX }

@[simp] def csrEvalComb (p : Params) (inp : InputPorts p) (t : Nat) (s : CsrState) :
    VVal .unsigned p.W × VVal .unsigned p.W × VVal .unsigned 1 :=
  let B : localparam := p.W - 1
  let d : VVal .unsigned p.W := (inp.i_csr_d_sel t) ?ᵥ (inp.i_csr_imm t) : (inp.i_rs1 t)
  let mstatus : VVal .unsigned p.W :=
    if h1 : p.W = 1 then
      VVal.castWidth h1.symm (((s.mstatus_mie &&& (inp.i_cnt3 t)) ||| ((inp.i_cnt11 t) ||| (inp.i_cnt12 t))))
    else if h4 : p.W = 4 then
      VVal.castWidth h4.symm
        (((inp.i_cnt11 t) ||| (s.mstatus_mie &&& (inp.i_cnt3 t))) ++ (0 : VVal .unsigned 2) ++ (inp.i_cnt12 t))
    else
      0
  let mcause_low  : VVal .unsigned p.W := VVal.slice 0 p.W s.mcause3_0
  let mcause_high : VVal .unsigned p.W := VVal.assignTo p.W .unsigned (s.mcause31 ++ (0 : VVal .unsigned B))
  let mcause : VVal .unsigned p.W :=
    (inp.i_cnt0to3 t) ?ᵥ mcause_low : ((inp.i_cnt_done t) ?ᵥ mcause_high : (0 : VVal .unsigned p.W))
  let csr_out : VVal .unsigned p.W :=
    (repBit p.W ((inp.i_mstatus_en t) &&& (inp.i_en t)) &&& mstatus) |||
    (inp.i_rf_csr_out t) |||
    (repBit p.W ((inp.i_mcause_en t) &&& (inp.i_en t)) &&& mcause)
  let csr_in : VVal .unsigned p.W :=
    ((inp.i_csr_source t) ==ᵥ CSR_SOURCE_EXT) ?ᵥ d :
    ((inp.i_csr_source t) ==ᵥ CSR_SOURCE_SET) ?ᵥ (csr_out ||| d) :
    ((inp.i_csr_source t) ==ᵥ CSR_SOURCE_CLR) ?ᵥ (csr_out &&& (~~~d)) :
    ((inp.i_csr_source t) ==ᵥ CSR_SOURCE_CSR) ?ᵥ csr_out :
    VVal.allX p.W .unsigned
  let timer_irq : VVal .unsigned 1 := (inp.i_mtip t) &&& s.mstatus_mie &&& s.mie_mtie
  (csr_out, csr_in, timer_irq)

@[simp] def csrSeqNext (p : Params) (inp : InputPorts p) (t : Nat) (s : CsrState) : CsrState :=
  let B : localparam := p.W - 1
  let (_, csr_in_t, timer_irq_t) := csrEvalComb p inp t s
  let next_timer_irq_r : VVal .unsigned 1 := (inp.i_trig_irq t) ?ᵥ timer_irq_t : s.timer_irq_r
  let new_irq_trig     : VVal .unsigned 1 :=
    (inp.i_trig_irq t) ?ᵥ (timer_irq_t &&& (!ᵥ s.timer_irq_r)) : s.o_new_irq
  let mie_after_wr : VVal .unsigned 1 :=
    ((inp.i_mie_en t) &&& (inp.i_cnt7 t)) ?ᵥ (csr_in_t⟦B⟧) : s.mie_mtie
  let mie_upd_en : VVal .unsigned 1 :=
    ((inp.i_trap t) &&& (inp.i_cnt_done t)) |||
    ((inp.i_mstatus_en t) &&& (inp.i_cnt3 t) &&& (inp.i_en t)) |||
    (inp.i_mret t)
  let mie_upd_val : VVal .unsigned 1 :=
    (!ᵥ (inp.i_trap t)) &&& ((inp.i_mret t) ?ᵥ s.mstatus_mpie : (csr_in_t⟦B⟧))
  let next_mstatus_mie : VVal .unsigned 1 := mie_upd_en ?ᵥ mie_upd_val : s.mstatus_mie
  let next_mstatus_mpie : VVal .unsigned 1 :=
    ((inp.i_trap t) &&& (inp.i_cnt_done t)) ?ᵥ s.mstatus_mie : s.mstatus_mpie
  let mc_en : VVal .unsigned 1 :=
    ((inp.i_mcause_en t) &&& (inp.i_en t) &&& (inp.i_cnt0to3 t)) |||
    ((inp.i_trap t) &&& (inp.i_cnt_done t))
  let sh_b2 : VVal .unsigned 1 := if p.W == 1 then s.mcause3_0⟦3⟧ else csr_in_t⟦if p.W == 1 then 0 else 2⟧
  let sh_b1 : VVal .unsigned 1 := if p.W == 1 then s.mcause3_0⟦2⟧ else csr_in_t⟦if p.W == 1 then 0 else 1⟧
  let sh_b0 : VVal .unsigned 1 := if p.W == 1 then s.mcause3_0⟦1⟧ else csr_in_t⟦0⟧
  let mc_b3 : VVal .unsigned 1 := ((inp.i_e_op t) &&& (!ᵥ (inp.i_ebreak t))) ||| ((!ᵥ (inp.i_trap t)) &&& (csr_in_t⟦B⟧))
  let mc_b2 : VVal .unsigned 1 := s.o_new_irq ||| (inp.i_mem_op t) ||| ((!ᵥ (inp.i_trap t)) &&& sh_b2)
  let mc_b1 : VVal .unsigned 1 := s.o_new_irq ||| (inp.i_e_op t) ||| ((inp.i_mem_op t) &&& (inp.i_mem_cmd t)) ||| ((!ᵥ (inp.i_trap t)) &&& sh_b1)
  let mc_b0 : VVal .unsigned 1 := s.o_new_irq ||| (inp.i_e_op t) ||| ((!ᵥ (inp.i_trap t)) &&& sh_b0)
  let next_mcause3_0 : VVal .unsigned 4 :=
    mc_en ?ᵥ (mc_b3 ++ mc_b2 ++ mc_b1 ++ mc_b0) : s.mcause3_0
  let next_mcause31 : VVal .unsigned 1 :=
    (((inp.i_mcause_en t) &&& (inp.i_cnt_done t)) ||| (inp.i_trap t)) ?ᵥ
      ((inp.i_trap t) ?ᵥ s.o_new_irq : (csr_in_t⟦B⟧)) : s.mcause31
  let has_reset : Bool := decide (p.RESET_STRATEGY ≠ "NONE")
  let next_o_new_irq : VVal .unsigned 1 :=
    generateIf has_reset ((inp.i_rst t) ?ᵥ (0 : VVal .unsigned 1) : new_irq_trig) new_irq_trig
  let next_mie_mtie  : VVal .unsigned 1 :=
    generateIf has_reset ((inp.i_rst t) ?ᵥ (0 : VVal .unsigned 1) : mie_after_wr) mie_after_wr
  { o_new_irq    := next_o_new_irq
    mstatus_mie  := next_mstatus_mie
    mstatus_mpie := next_mstatus_mpie
    mie_mtie     := next_mie_mtie
    mcause31     := next_mcause31
    mcause3_0    := next_mcause3_0
    timer_irq_r  := next_timer_irq_r }

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let seq_regs : Signal CsrState :=
      always_posedge (csrSeqNext p inp)
    let o_new_irq : reg 1    := fun t => (seq_regs t).o_new_irq
    let csr_out   : wire p.W := assign (fun t => (csrEvalComb p inp t (seq_regs t)).1)
    let csr_in    : wire p.W := assign (fun t => (csrEvalComb p inp t (seq_regs t)).2.1)
    let o_q       : wire p.W := assign csr_out
    let o_csr_in  : wire p.W := assign csr_in
    { o_new_irq, o_csr_in, o_q }

end ServCsr
