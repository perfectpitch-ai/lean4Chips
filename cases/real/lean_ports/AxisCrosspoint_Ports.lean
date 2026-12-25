/-
  AxisCrosspoint_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/axis_crosspoint.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace AxisCrosspoint

/-- 模块构造参数束（完整覆盖 `axis_crosspoint.v` 全部 12 个模块级 `parameter`）。 -/
structure Params where
  S_COUNT     : parameter := 4
  M_COUNT     : parameter := 4
  DATA_WIDTH  : parameter := 8
  KEEP_ENABLE : parameter Bool := false
  KEEP_WIDTH  : parameter := 1
  LAST_ENABLE : parameter Bool := true
  ID_ENABLE   : parameter Bool := false
  ID_WIDTH    : parameter := 8
  DEST_ENABLE : parameter Bool := false
  DEST_WIDTH  : parameter := 8
  USER_ENABLE : parameter Bool := true
  USER_WIDTH  : parameter := 1

/-- 派生端口位宽参数 `parameter CL_S_COUNT = $clog2(S_COUNT)`。 -/
@[simp] def Params.CL_S_COUNT (p : Params) : localparam :=
  clog2 p.S_COUNT

/-- 模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  rst           : wire 1
  s_axis_tdata  : wire (p.S_COUNT * p.DATA_WIDTH)
  s_axis_tkeep  : wire (p.S_COUNT * p.KEEP_WIDTH)
  s_axis_tvalid : wire p.S_COUNT
  s_axis_tlast  : wire p.S_COUNT
  s_axis_tid    : wire (p.S_COUNT * p.ID_WIDTH)
  s_axis_tdest  : wire (p.S_COUNT * p.DEST_WIDTH)
  s_axis_tuser  : wire (p.S_COUNT * p.USER_WIDTH)
  select        : wire (p.M_COUNT * p.CL_S_COUNT)

/-- 模块输出端口束。 -/
structure OutputPorts (p : Params := {}) where
  m_axis_tdata  : wire (p.M_COUNT * p.DATA_WIDTH)
  m_axis_tkeep  : wire (p.M_COUNT * p.KEEP_WIDTH)
  m_axis_tvalid : wire p.M_COUNT
  m_axis_tlast  : wire p.M_COUNT
  m_axis_tid    : wire (p.M_COUNT * p.ID_WIDTH)
  m_axis_tdest  : wire (p.M_COUNT * p.DEST_WIDTH)
  m_axis_tuser  : wire (p.M_COUNT * p.USER_WIDTH)

end AxisCrosspoint
