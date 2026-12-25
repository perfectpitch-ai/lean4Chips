/-
  UartTx_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import UartTx_Ports

open Verilog05

namespace UartTx

/-- 标准 8-bit 8N1 帧数据位宽配置。 -/
def valid_params (p : Params) : Prop :=
  p.DATA_WIDTH = 8

def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格（跨 4 拍复位就绪、AXI-Stream 握手与起始位发射协议）：
    第 `t` 拍同步复位后：
    - `t + 1` 拍空闲（`txd = 1, busy = 0`）；
    - `t + 2` 拍拉高 `s_axis_tready = 1` 与上游 `s_axis_tvalid = 1` 完成握手，串行线仍维持空闲高电平 `txd = 1`；
    - `t + 3` 拍立即拉低串行线输出起始位 `txd = 0`、置忙 `busy = 1` 并撤回 `s_axis_tready = 0`。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    inp.rst t = 1 →
    inp.rst (t + 1) = 0 → inp.s_axis_tvalid (t + 1) = 0 →
    inp.rst (t + 2) = 0 → inp.s_axis_tvalid (t + 2) = 1 →
    out.txd           (t + 1) = 1 ∧
    out.busy          (t + 1) = 0 ∧
    out.s_axis_tready (t + 2) = 1 ∧
    out.txd           (t + 2) = 1 ∧
    out.txd           (t + 3) = 0 ∧
    out.busy          (t + 3) = 1 ∧
    out.s_axis_tready (t + 3) = 0

end UartTx
