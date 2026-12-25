/-
  UartRx_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/uart_rx.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace UartRx

/-- 模块构造参数束（对应 `parameter DATA_WIDTH = 8`）。 -/
structure Params where
  DATA_WIDTH : parameter := 8

/-- 模块输入端口束。 -/
structure InputPorts (_p : Params := {}) where
  rst           : wire 1
  m_axis_tready : wire 1
  rxd           : wire 1
  prescale      : wire 16

/-- 模块输出端口束。 -/
structure OutputPorts (p : Params := {}) where
  m_axis_tdata  : wire p.DATA_WIDTH
  m_axis_tvalid : wire 1
  busy          : wire 1
  overrun_error : wire 1
  frame_error   : wire 1

end UartRx
