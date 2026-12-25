/-
  ServCsr_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import ServCsr_Ports

open Verilog05

namespace ServCsr

/-- SERV 标准复位策略与串行位宽配置（`W = 1` 或 `W = 4`）。 -/
def valid_params (p : Params) : Prop :=
  p.RESET_STRATEGY = "MINI" ∧ (p.W = 1 ∨ p.W = 4)

def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格：
    1. 原子读-改-写 CSR ALU 四模式完备性（`CSR / EXT / SET / CLR`）；
    2. `W = 1` 跨 4 拍特权中断使能栈黑盒协议：写入 `mie_bit` -> Trap 陷入压栈并清零 `MIE = 0` -> `MRET` 弹栈精确恢复 `MIE = mie_bit`。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  (∀ (t : Nat),
    inp.i_mstatus_en t = 0 →
    inp.i_mcause_en t = 0 →
    inp.i_csr_d_sel t = 0 →
    (inp.i_rf_csr_out t).isTwoState = true →
    (inp.i_rs1 t).isTwoState = true →
    out.o_q t = inp.i_rf_csr_out t ∧
    (inp.i_csr_source t = CSR_SOURCE_CSR → out.o_csr_in t = inp.i_rf_csr_out t) ∧
    (inp.i_csr_source t = CSR_SOURCE_EXT → out.o_csr_in t = inp.i_rs1 t) ∧
    (inp.i_csr_source t = CSR_SOURCE_SET → out.o_csr_in t = ((inp.i_rf_csr_out t) ||| (inp.i_rs1 t))) ∧
    (inp.i_csr_source t = CSR_SOURCE_CLR → out.o_csr_in t = ((inp.i_rf_csr_out t) &&& (~~~(inp.i_rs1 t))))) ∧
  (∀ (h1 : p.W = 1) (t : Nat) (mie_bit : VVal .unsigned 1),
    mie_bit.isTwoState = true →
    inp.i_trap t = 0 → inp.i_mret t = 0 →
    inp.i_mstatus_en t = 1 → inp.i_cnt3 t = 1 → inp.i_en t = 1 →
    inp.i_csr_source t = CSR_SOURCE_EXT → inp.i_csr_d_sel t = 1 →
    VVal.castWidth h1 (inp.i_csr_imm t) = mie_bit →
    inp.i_trap (t + 1) = 1 → inp.i_cnt_done (t + 1) = 1 →
    inp.i_trap (t + 2) = 0 → inp.i_mret (t + 2) = 1 →
    inp.i_mstatus_en (t + 2) = 1 → inp.i_mcause_en (t + 2) = 0 →
    inp.i_en (t + 2) = 1 → inp.i_cnt3 (t + 2) = 1 →
    inp.i_cnt11 (t + 2) = 0 → inp.i_cnt12 (t + 2) = 0 → inp.i_rf_csr_out (t + 2) = 0 →
    inp.i_mstatus_en (t + 3) = 1 → inp.i_mcause_en (t + 3) = 0 →
    inp.i_en (t + 3) = 1 → inp.i_cnt3 (t + 3) = 1 →
    inp.i_cnt11 (t + 3) = 0 → inp.i_cnt12 (t + 3) = 0 → inp.i_rf_csr_out (t + 3) = 0 →
    out.o_q (t + 2) = 0 ∧
    VVal.castWidth h1 (out.o_q (t + 3)) = mie_bit)

end ServCsr
