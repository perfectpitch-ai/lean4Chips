/-
  AxisFrameLen_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import AxisFrameLen_Ports

open Verilog05

namespace AxisFrameLen

/-- 标准 32-bit AXI-Stream 字节掩码配置。 -/
def valid_params (p : Params) : Prop :=
  p = {}

def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格（跨 4 拍双拍数据帧统计与单拍脉冲自动清零）：
    复位清零后连续接收 4 字节首拍（`tkeep = 4'b1111, tlast = 0`）与 3 字节尾拍（`tkeep = 4'b0111, tlast = 1`），
    在 `t + 3` 拍精确输出总长 `frame_len = 7` 与单拍有效标志 `frame_len_valid = 1`，并在 `t + 4` 拍自动归零。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    inp.rst t = 1 →
    inp.rst (t + 1) = 0 → inp.monitor_axis_tvalid (t + 1) = 1 →
    inp.monitor_axis_tready (t + 1) = 1 → inp.monitor_axis_tkeep (t + 1) = 0b1111 →
    inp.monitor_axis_tlast (t + 1) = 0 →
    inp.rst (t + 2) = 0 → inp.monitor_axis_tvalid (t + 2) = 1 →
    inp.monitor_axis_tready (t + 2) = 1 → inp.monitor_axis_tkeep (t + 2) = 0b0111 →
    inp.monitor_axis_tlast (t + 2) = 1 →
    inp.rst (t + 3) = 0 → inp.monitor_axis_tvalid (t + 3) = 0 →
    out.frame_len       (t + 3) = 7 ∧
    out.frame_len_valid (t + 3) = 1 ∧
    out.frame_len       (t + 4) = 0 ∧
    out.frame_len_valid (t + 4) = 0

end AxisFrameLen
