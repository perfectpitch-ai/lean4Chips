/-
  UartRx_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import UartRx_Ports

open Verilog05

namespace UartRx

/-- 标准 8-bit 8N1 帧数据位宽配置。 -/
def valid_params (p : Params) : Prop :=
  p.DATA_WIDTH = 8

def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格（跨 3 拍同步复位清零与起始位下降沿触发忙状态时序规格）：
    第 `t` 拍复位后，`t + 1` 拍所有状态标志（`tvalid, busy, overrun_error, frame_error`）全清为 `0`；
    当 `t + 1` 拍输入起始位低电平 `rxd = 0` 且 `t + 2` 拍保持非复位时，`t + 3` 拍输出 `busy = 1` 进入帧过采样接收。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    inp.rst t = 1 →
    inp.rst (t + 1) = 0 → inp.rxd (t + 1) = 0 →
    inp.rst (t + 2) = 0 →
    out.m_axis_tvalid (t + 1) = 0 ∧
    out.busy          (t + 1) = 0 ∧
    out.overrun_error (t + 1) = 0 ∧
    out.frame_error   (t + 1) = 0 ∧
    out.busy          (t + 3) = 1

end UartRx
