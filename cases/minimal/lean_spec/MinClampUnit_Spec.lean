/-
  MinClampUnit_Spec
  [Step 3: 基于 MinClampUnit_Ports 与设计需求独立盲写的受约束功能规格]
-/
import MinClampUnit_Ports

open Verilog05

namespace MinClampUnit

/-- 【标准接口 1：参数合法域】验证默认综合参数位宽 `WIDTH = 8`。 -/
def valid_params (p : Params) : Prop :=
  p.WIDTH = 8

/-- 【标准接口 2：全局输入环境前提】所有输入端口在任意周期 `t` 均为无 `X/Z` 的确定二值信号。 -/
def assume_env (p : Params) (inp : InputPorts p) : Prop :=
  ∀ (t : Nat),
    (inp.din t).isTwoState = true ∧
    (inp.hi_lim t).isTwoState = true

/-- 【标准接口 3：核心功能规格】纯组合无符号上限钳位器（零周期延迟）的当拍输出规格：
    1. 超限标志 `clamped` 等于当拍 `din` 与 `hi_lim` 的四态无符号严格大于比较结果；
    2. 当 `din` 无符号严格大于 `hi_lim` 时，当拍 `dout` 钳位为 `hi_lim`；
    3. 当 `din` 无符号小于等于 `hi_lim` 时，当拍 `dout` 原样透传 `din`。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    out.clamped t = ((inp.din t) >ᵥ (inp.hi_lim t)) ∧
    (((inp.din t) >ᵥ (inp.hi_lim t)) = 1 → out.dout t = inp.hi_lim t) ∧
    (((inp.din t) <=ᵥ (inp.hi_lim t)) = 1 → out.dout t = inp.din t)

end MinClampUnit
