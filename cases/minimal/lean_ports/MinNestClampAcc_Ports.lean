/-
  MinNestClampAcc_Ports
  [Step 1: 翻译器自动生成 - 父模块共享端口与参数契约基座]
  对照 `cases/minimal/rtl/min_nest_clamp_acc.v` 中 `module min_nest_clamp_acc` 头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace MinNestClampAcc

/-- 父模块构造参数束（对应 `parameter WIDTH = 8`）。 -/
structure Params where
  WIDTH : parameter := 8

/-- 父模块输入端口束（主采样时钟 `clk` 隐式对应离散周期索引 `t : Nat`）。 -/
structure InputPorts (p : Params := {}) where
  rst    : wire 1
  en     : wire 1
  a      : wire p.WIDTH
  b      : wire p.WIDTH
  hi_lim : wire p.WIDTH

/-- 父模块输出端口束（`any_clamped` 为组合输出 `wire 1`，`sum_q` 为时序寄存器输出 `reg (p.WIDTH + 1)`）。 -/
structure OutputPorts (p : Params := {}) where
  any_clamped : wire 1
  sum_q       : reg (p.WIDTH + 1)

end MinNestClampAcc
