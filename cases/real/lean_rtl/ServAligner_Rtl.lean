/-
  ServAligner_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/serv_aligner.v`：RISC-V 32/16 位压缩指令 Wishbone 取指对齐器。
-/
import ServAligner_Ports

open Verilog05

namespace ServAligner

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let lower_hw : reg 16 :=
      always_posedge fun t prev =>
        (inp.i_wb_ibus_ack t) ?ᵥ (inp.i_wb_ibus_rdt t)⟦31 : 16⟧ : prev

    let ctrl_misal : reg 1 :=
      always_posedge fun t prev =>
        let toggle_en : VVal .unsigned 1 := (inp.i_wb_ibus_ack t) &&& (inp.i_ibus_adr t)⟦1⟧
        (inp.rst t) ?ᵥ (0 : VVal .unsigned 1) :
          (toggle_en ?ᵥ (!ᵥ prev) : prev)

    let ibus_rdt_concat : wire 32 :=
      assign (fun t => (inp.i_wb_ibus_rdt t)⟦15 : 0⟧ ++ (lower_hw t))

    let ack_en : wire 1 :=
      assign (fun t => !ᵥ ((inp.i_ibus_adr t)⟦1⟧ &&& (!ᵥ (ctrl_misal t))))

    let o_wb_ibus_adr : wire 32 :=
      assign (fun t => (ctrl_misal t) ?ᵥ ((inp.i_ibus_adr t) + (4 : VVal .unsigned 32)) : (inp.i_ibus_adr t))
    let o_wb_ibus_cyc : wire 1 :=
      assign inp.i_ibus_cyc
    let o_ibus_ack : wire 1 :=
      assign (inp.i_wb_ibus_ack &&& ack_en)
    let o_ibus_rdt : wire 32 :=
      assign (fun t => (ctrl_misal t) ?ᵥ (ibus_rdt_concat t) : (inp.i_wb_ibus_rdt t))

    { o_ibus_rdt, o_ibus_ack, o_wb_ibus_adr, o_wb_ibus_cyc }

end ServAligner
