/-
  FatalVecAdd_Spec
  [Step 3: 基于设计意图与 Ports 独立盲写的正确规格]
  规格要求：延迟 1 个时钟周期输出两个输入向量之和（`rst = 1` 时下一拍清零，`rst = 0` 时下一拍 `y(t+1) = a(t) + b(t)`）。
  本文件不接触 `_Rtl`，自身同样 100% 独立通过编译。
-/
import FatalVecAdd_Ports

open Verilog05

namespace FatalVecAdd

def valid_params (p : Params) : Prop :=
  p.W = 8

def assume_env (p : Params) (inp : InputPorts p) : Prop :=
  ∀ (t : Nat),
    (inp.rst t).isTwoState = true ∧
    (inp.a t).isTwoState   = true ∧
    (inp.b t).isTwoState   = true

/-- 正确的设计规格：1 周期延迟向量加法器 `y(t + 1) = a(t) + b(t)`。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    (inp.rst t = 1 → out.y (t + 1) = 0) ∧
    (inp.rst t = 0 → out.y (t + 1) = (inp.a t) + (inp.b t))

end FatalVecAdd
