/-
  AxisCrosspoint_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import AxisCrosspoint_Ports

open Verilog05

namespace AxisCrosspoint

/-- 标准 4×4 交叉矩阵默认配置。 -/
def valid_params (p : Params) : Prop :=
  p = {}

def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格（两拍流水线 `t ↦ t + 2` 全主通道精确交叉路由定理）：
    当第 `t` 拍与第 `t + 1` 拍未复位时，对任意输出主通道 `m < p.M_COUNT`，
    第 `t + 2` 拍该主通道输出的 `tdata`、`tvalid`、`tlast`、`tuser` 切片严格等于
    第 `t` 拍路由选择向量 `select` 为主通道 `m` 选定的源从通道在第 `t` 拍的输入值。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    inp.rst t = 0 →
    inp.rst (t + 1) = 0 →
    (inp.select t).isTwoState = true →
    (inp.s_axis_tdata t).isTwoState = true →
    (inp.s_axis_tvalid t).isTwoState = true →
    (inp.s_axis_tlast t).isTwoState = true →
    (inp.s_axis_tuser t).isTwoState = true →
    ∀ (m : Nat), m < p.M_COUNT →
      let sel_m : VVal .unsigned p.CL_S_COUNT :=
        VVal.slice (m * p.CL_S_COUNT) p.CL_S_COUNT (inp.select t)
      let src_d_off : VVal .unsigned 32 :=
        VVal.mulCtx sel_m (VVal.ofInt 32 .signed (Int.ofNat p.DATA_WIDTH)) 32
      let src_u_off : VVal .unsigned 32 :=
        VVal.mulCtx sel_m (VVal.ofInt 32 .signed (Int.ofNat p.USER_WIDTH)) 32
      VVal.slice (m * p.DATA_WIDTH) p.DATA_WIDTH (out.m_axis_tdata (t + 2)) =
        (inp.s_axis_tdata t)⟦src_d_off +: p.DATA_WIDTH⟧ ∧
      (out.m_axis_tvalid (t + 2))⟦m⟧ = (inp.s_axis_tvalid t).bit sel_m ∧
      (out.m_axis_tlast  (t + 2))⟦m⟧ = (inp.s_axis_tlast  t).bit sel_m ∧
      VVal.slice (m * p.USER_WIDTH) p.USER_WIDTH (out.m_axis_tuser (t + 2)) =
        (inp.s_axis_tuser t)⟦src_u_off +: p.USER_WIDTH⟧

end AxisCrosspoint
