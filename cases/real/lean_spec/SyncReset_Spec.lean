/-
  SyncReset_Spec
  [Step 3: 基于 Ports 独立编写的纯外部引脚功能规格（对 Rtl 盲写）]
-/
import SyncReset_Ports

open Verilog05

namespace SyncReset

/-- 参数合法域（标准两级或三级同步释放链配置 `N = 2 ∨ N = 3`）。 -/
def valid_params (p : Params) : Prop :=
  p.N = 2

/-- 全局输入环境前提（无额外背景约束）。 -/
def assume_env (_p : Params) (_inp : InputPorts _p) : Prop :=
  True

/-- 核心功能规格：
    1. 异步立即置位：任意周期 `t` 只要 `rst t = 1`，输出 `out t` 当拍立即为 `1`；
    2. 两级同步释放：周期 `t` 处于复位 `rst = 1`，随后 `t+1 .. t+3` 保持 `rst = 0`，
       输出在 `t+1, t+2` 维持 `1`，并在 `t+3` 精确同步释放为 `0`。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  (∀ (t : Nat), inp.rst t = 1 → out.out t = 1) ∧
  (∀ (t : Nat),
    inp.rst t = 1 →
    inp.rst (t + 1) = 0 →
    inp.rst (t + 2) = 0 →
    inp.rst (t + 3) = 0 →
    out.out (t + 1) = 1 ∧ out.out (t + 2) = 1 ∧ out.out (t + 3) = 0)

end SyncReset
