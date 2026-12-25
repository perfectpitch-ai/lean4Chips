/-
  ServAligner_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import ServAligner_Ports

open Verilog05

namespace ServAligner

def valid_params (_p : Params) : Prop :=
  True

def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格：
    1. 32 位字对齐地址（`adr[1] = 0`）：复位后单拍零延迟直通地址、应答与指令数据；
    2. 16 位半字非对齐地址（`pc[1] = 1`）：首拍访问 `pc` 并抑制 `o_ibus_ack = 0` 缓存高半字，
       次拍自动访问 `pc + 4`、拉高 `o_ibus_ack = 1` 并拼接输出完整 32 位指令 `{w_hi[15:0], w_lo[31:16]}`。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  (∀ (t : Nat),
    inp.rst t = 1 →
    (inp.i_wb_ibus_ack (t + 1)).isTwoState = true →
    (inp.i_ibus_adr (t + 1))⟦1⟧ = 0 →
    out.o_wb_ibus_adr (t + 1) = inp.i_ibus_adr (t + 1) ∧
    out.o_ibus_ack    (t + 1) = inp.i_wb_ibus_ack (t + 1) ∧
    out.o_ibus_rdt    (t + 1) = inp.i_wb_ibus_rdt (t + 1)) ∧
  (∀ (t : Nat) (pc w_lo w_hi : VVal .unsigned 32),
    pc⟦1⟧ = 1 →
    inp.rst t = 1 →
    inp.rst (t + 1) = 0 →
    inp.i_ibus_adr (t + 1) = pc →
    inp.i_wb_ibus_rdt (t + 1) = w_lo →
    inp.i_wb_ibus_ack (t + 1) = 1 →
    inp.i_ibus_adr (t + 2) = pc →
    inp.i_wb_ibus_rdt (t + 2) = w_hi →
    inp.i_wb_ibus_ack (t + 2) = 1 →
    out.o_wb_ibus_adr (t + 1) = pc ∧
    out.o_ibus_ack    (t + 1) = 0 ∧
    out.o_wb_ibus_adr (t + 2) = (pc + (4 : VVal .unsigned 32)) ∧
    out.o_ibus_ack    (t + 2) = 1 ∧
    out.o_ibus_rdt    (t + 2) = (w_hi⟦15 : 0⟧ ++ w_lo⟦31 : 16⟧))

end ServAligner
