/-
  FatalVecAdd_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/fatal_case/rtl/fatal_vec_add.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace FatalVecAdd

/-- 模块构造参数束（默认 8-bit 向量位宽）。 -/
structure Params where
  W : parameter := 8

/-- 模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  rst : wire 1
  a   : wire p.W
  b   : wire p.W

/-- 模块输出端口束（`output reg [W-1:0] y`）。 -/
structure OutputPorts (p : Params := {}) where
  y   : reg p.W

end FatalVecAdd
