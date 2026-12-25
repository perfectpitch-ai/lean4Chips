/-
  PriorityEncoder_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import PriorityEncoder_Ports

open Verilog05

namespace PriorityEncoder

/-- 支持 2 层与 3 层二叉树实例验证（`WIDTH = 4 ∨ WIDTH = 8`，且同时覆盖 MSB 优先与 LSB 优先两种模式）。 -/
def valid_params (p : Params) : Prop :=
  p.WIDTH = 4 ∨ p.WIDTH = 8

def assume_env (p : Params) (inp : InputPorts p) : Prop :=
  ∀ (t : Nat), (inp.input_unencoded t).isTwoState = true

/-- 核心功能规格：
    1. `output_valid` 充要判定输入非零；
    2. 输入非零时，`output_unencoded` 恒等于 `1 <<< output_encoded` 独热码，且是输入的子集位；
    3. `LSB_HIGH_PRIORITY = false` 时命中最高有效 `1` 位（减去该独热位后严格小于该独热位）；
       `LSB_HIGH_PRIORITY = true` 时命中最低有效 `1` 位（严格等于二补数最低置位公式 `x & (-x)`）。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    let x := (inp.input_unencoded t).valOf
    let v := (out.output_valid t).valOf
    let e := (out.output_encoded t).valOf
    let u := (out.output_unencoded t).valOf
    ((v == 1#1) = (x != 0#p.WIDTH)) ∧
    (x != 0#p.WIDTH →
      u = ((1#p.WIDTH) <<< e) ∧
      (if p.LSB_HIGH_PRIORITY then
        u = (x &&& (-x))
      else
        (x &&& u) = u ∧ (x - u).ult u = true))

end PriorityEncoder
