/-
  UartTx_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/uart_tx.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace UartTx

/-- 模块构造参数束（对应 `parameter DATA_WIDTH = 8`）。 -/
structure Params where
  DATA_WIDTH : parameter := 8

/-- 模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  rst           : wire 1
  s_axis_tdata  : wire p.DATA_WIDTH
  s_axis_tvalid : wire 1
  prescale      : wire 16

/-- 模块输出端口束。 -/
structure OutputPorts (_p : Params := {}) where
  s_axis_tready : wire 1
  txd           : wire 1
  busy          : wire 1

end UartTx
