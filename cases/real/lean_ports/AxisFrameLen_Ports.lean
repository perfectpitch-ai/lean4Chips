/-
  AxisFrameLen_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/axis_frame_len.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace AxisFrameLen

/-- 模块构造参数束（默认对应 32-bit AXI-Stream、`KEEP_WIDTH = 4`、`LEN_WIDTH = 16`）。 -/
structure Params where
  DATA_WIDTH  : parameter := 32
  KEEP_ENABLE : parameter Bool := true
  KEEP_WIDTH  : parameter := 4
  LEN_WIDTH   : parameter := 16

/-- 模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  rst                 : wire 1
  monitor_axis_tkeep  : wire p.KEEP_WIDTH
  monitor_axis_tvalid : wire 1
  monitor_axis_tready : wire 1
  monitor_axis_tlast  : wire 1

/-- 模块输出端口束。 -/
structure OutputPorts (p : Params := {}) where
  frame_len       : wire p.LEN_WIDTH
  frame_len_valid : wire 1

end AxisFrameLen
