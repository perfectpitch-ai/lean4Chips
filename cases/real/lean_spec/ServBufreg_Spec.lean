/-
  ServBufreg_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import ServBufreg_Ports

open Verilog05

namespace ServBufreg

/-- SERV `serv_bufreg` 官方支持的生成分支位宽（`W = 1` 或 `W = 4`）。 -/
def valid_params (p : Params) : Prop :=
  p.W = 1 ∨ p.W = 4

def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格：
    1. 数据总线地址字对齐不变式：对全部合法位宽 `W ∈ {1, 4}` 与任意周期 `t`（含上电 `'bx` 拍），`o_dbus_adr[1:0]` 恒为确定 `2'b00`；
    2. `W = 4` 移位推进与动态 `+:` 抽头对齐：当 `i_en = 1, i_init = 0` 时，下一拍 `o_ext_rs1` 精确执行 4-bit 逻辑/算术右移，
       且右移模式下 `o_q` 当拍精确按 `i_shamt[1:0]` 从 `o_ext_rs1` 抽出 4-bit 窗口。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  (∀ (t : Nat), (out.o_dbus_adr t)⟦1 : 0⟧ = 0) ∧
  (∀ (h4 : p.W = 4) (t : Nat),
    inp.i_en t = 1 →
    inp.i_init t = 0 →
    (inp.i_shamt t).isTwoState = true →
    (inp.i_sh_signed t).isTwoState = true →
    ((out.o_ext_rs1 t).isTwoState = true →
      (out.o_ext_rs1 (t + 1)).valOf =
        (bif (inp.i_sh_signed t).valOf == 1#1
         then (out.o_ext_rs1 t).valOf.sshiftRight 4
         else (out.o_ext_rs1 t).valOf >>> 4)) ∧
    ((out.o_ext_rs1 t).isTwoState = true →
      inp.i_shift_op t = 1 → inp.i_right_shift_op t = 1 →
      (VVal.castWidth h4 (out.o_q t)).valOf =
        (((out.o_ext_rs1 t).valOf >>> ((inp.i_shamt t).valOf.extractLsb' 0 2)).extractLsb' 0 4)))

end ServBufreg
