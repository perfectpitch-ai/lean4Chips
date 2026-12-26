/-
  MinClampUnit_Ports
  [Step 1: 翻译器自动生成 - 子模块共享端口与参数契约基座]
  对照 `cases/minimal/rtl/min_nest_clamp_acc.v` 中 `module min_clamp_unit` 头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace MinClampUnit

/-- 子模块构造参数束（对应 `parameter WIDTH = 8`）。 -/
structure Params where
  WIDTH : parameter := 8

/-- 子模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  din    : wire p.WIDTH
  hi_lim : wire p.WIDTH

/-- 子模块输出端口束。 -/
structure OutputPorts (p : Params := {}) where
  dout    : wire p.WIDTH
  clamped : wire 1

end MinClampUnit
