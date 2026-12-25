/-
  MinSeqCounter_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/minimal/rtl/min_seq_counter.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace MinSeqCounter

/-- 模块构造参数束（对应 `parameter WIDTH = 4`）。 -/
structure Params where
  WIDTH : parameter := 4

/-- 模块输入端口束（主采样时钟 `clk` 隐式对应离散周期索引 `t : Nat`）。 -/
structure InputPorts (p : Params := {}) where
  rst      : wire 1
  en       : wire 1
  load     : wire 1
  load_val : wire p.WIDTH
  limit    : wire p.WIDTH

/-- 模块输出端口束（`count` 为 `output reg`，`at_limit` 为 `output wire`）。 -/
structure OutputPorts (p : Params := {}) where
  count    : reg p.WIDTH
  at_limit : wire 1

end MinSeqCounter
