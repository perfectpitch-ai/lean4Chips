/-
  ServAligner_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/serv_aligner.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace ServAligner

/-- 模块构造参数束（`serv_aligner` 无模块级 `parameter`）。 -/
structure Params where

/-- 模块输入端口束。 -/
structure InputPorts (_p : Params := {}) where
  rst           : wire 1
  i_ibus_adr    : wire 32
  i_ibus_cyc    : wire 1
  i_wb_ibus_rdt : wire 32
  i_wb_ibus_ack : wire 1

/-- 模块输出端口束。 -/
structure OutputPorts (_p : Params := {}) where
  o_ibus_rdt    : wire 32
  o_ibus_ack    : wire 1
  o_wb_ibus_adr : wire 32
  o_wb_ibus_cyc : wire 1

end ServAligner
