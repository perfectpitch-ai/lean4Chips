/-
  MinClampUnit_Rtl
  [Step 2: 翻译器自动生成 - 子模块纯硬件实现层]
  对照 `cases/minimal/rtl/min_nest_clamp_acc.v` 中 `module min_clamp_unit` 内部逻辑（零规格、零定理）。
-/
import MinClampUnit_Ports

open Verilog05

namespace MinClampUnit

/-- 对照 `module min_clamp_unit #(parameter WIDTH = 8)`：
    纯组合无符号上限钳位器，超限时置 `clamped = 1` 并钳位输出 `hi_lim`，否则透传 `din`。 -/
def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    -- [Comb] 对照 `assign clamped = (din > hi_lim);`
    let clamped : wire 1 :=
      assign (fun t => (inp.din t) >ᵥ (inp.hi_lim t))
    -- [Comb] 对照 `assign dout = clamped ? hi_lim : din;`
    let dout : wire p.WIDTH :=
      assign (fun t => (clamped t) ?ᵥ (inp.hi_lim t) : (inp.din t))
    { dout := dout, clamped := clamped }

/-! ### 组合钳位真值快速 `#guard` 互锁校验 -/

#guard
  let stim : InputPorts {} := {
    din    := Signal.ofList 0 [30, 100, 150]
    hi_lim := Signal.const 100
  }
  let out := rtl {} stim
  out.dout 0 == 30  && out.clamped 0 == 0 &&
  out.dout 1 == 100 && out.clamped 1 == 0 &&
  out.dout 2 == 100 && out.clamped 2 == 1

end MinClampUnit
