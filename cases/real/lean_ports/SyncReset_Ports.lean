/-
  SyncReset_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/sync_reset.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace SyncReset

/-- 模块构造参数束（对应 `parameter N = 2`）。 -/
structure Params where
  N : parameter := 2

/-- 模块输入端口束（主时钟 `clk` 隐式对应离散周期索引 `t : Nat`）。 -/
structure InputPorts (_p : Params := {}) where
  rst : wire 1

/-- 模块输出端口束。 -/
structure OutputPorts (_p : Params := {}) where
  out : wire 1

end SyncReset
