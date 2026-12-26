/-
  MinNestClampAcc_Spec
  [Step 3: 基于 MinNestClampAcc_Ports 与设计需求独立盲写的受约束功能规格]
-/
import MinNestClampAcc_Ports

open Verilog05

namespace MinNestClampAcc

/-- 【标准接口 1：参数合法域】验证默认综合参数位宽 `WIDTH = 8`。 -/
def valid_params (p : Params) : Prop :=
  p.WIDTH = 8

/-- 【标准接口 2：全局输入环境前提】所有输入端口在任意周期 `t` 均为无 `X/Z` 的确定二值信号。 -/
def assume_env (p : Params) (inp : InputPorts p) : Prop :=
  ∀ (t : Nat),
    (inp.rst t).isTwoState = true ∧
    (inp.en t).isTwoState = true ∧
    (inp.a t).isTwoState = true ∧
    (inp.b t).isTwoState = true ∧
    (inp.hi_lim t).isTwoState = true

/-- 【标准接口 3：核心功能规格】双通道无符号上限钳位组合超限标志与零扩展求和流水状态转移。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    let clamp_a := ((inp.a t) >ᵥ (inp.hi_lim t)) ?ᵥ (inp.hi_lim t) : (inp.a t)
    let clamp_b := ((inp.b t) >ᵥ (inp.hi_lim t)) ?ᵥ (inp.hi_lim t) : (inp.b t)
    let zext_a  := VVal.assignTo (p.WIDTH + 1) .unsigned ((0 : VVal .unsigned 1) ++ clamp_a)
    let zext_b  := VVal.assignTo (p.WIDTH + 1) .unsigned ((0 : VVal .unsigned 1) ++ clamp_b)
    out.any_clamped t = (((inp.a t) >ᵥ (inp.hi_lim t)) ||| ((inp.b t) >ᵥ (inp.hi_lim t))) ∧
    (inp.rst t = 1 → out.sum_q (t + 1) = 0) ∧
    (inp.rst t = 0 → inp.en t = 1 → out.sum_q (t + 1) = zext_a + zext_b) ∧
    (inp.rst t = 0 → inp.en t = 0 → out.sum_q (t + 1) = out.sum_q t)

end MinNestClampAcc
