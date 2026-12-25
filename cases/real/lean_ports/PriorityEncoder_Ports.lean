/-
  PriorityEncoder_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/priority_encoder.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace PriorityEncoder

/-- 模块构造参数束（对应 `parameter WIDTH = 4, LSB_HIGH_PRIORITY = 0`）。 -/
structure Params where
  WIDTH             : parameter := 4
  LSB_HIGH_PRIORITY : parameter Bool := false

/-- 模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  input_unencoded : wire p.WIDTH

/-- 模块输出端口束（编码位宽由 `$clog2(WIDTH)` 动态决定）。 -/
structure OutputPorts (p : Params := {}) where
  output_valid     : wire 1
  output_encoded   : wire (clog2 p.WIDTH)
  output_unencoded : wire p.WIDTH

end PriorityEncoder
