/-
  MinNestClampAcc_Rtl
  [Step 2: 翻译器自动生成 - 层次化父模块纯硬件实现层]
  对照 `cases/minimal/rtl/min_nest_clamp_acc.v` 中 `module min_nest_clamp_acc` 内部逻辑（双子模块例化，零规格、零定理）。
-/
import MinNestClampAcc_Ports
import MinClampUnit_Rtl

open Verilog05

namespace MinNestClampAcc

/-- 对照 `module min_nest_clamp_acc #(parameter WIDTH = 8)`：
    双例化子模块 `MinClampUnit.rtl`（`u_clamp_a` 与 `u_clamp_b`），
    组合输出双通道超限或标志 `any_clamped`，并在上升沿带同步复位与使能锁存零扩展钳位和 `sum_q`。 -/
def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    -- [Submodule 1] 对照 `min_clamp_unit #(.WIDTH(WIDTH)) u_clamp_a (...)`
    let u_clamp_a :=
      Module.instantiate "u_clamp_a" (MinClampUnit.rtl { WIDTH := p.WIDTH }) {
        din    := portWire p.WIDTH .unsigned inp.a
        hi_lim := portWire p.WIDTH .unsigned inp.hi_lim
      }
    -- [Submodule 2] 对照 `min_clamp_unit #(.WIDTH(WIDTH)) u_clamp_b (...)`
    let u_clamp_b :=
      Module.instantiate "u_clamp_b" (MinClampUnit.rtl { WIDTH := p.WIDTH }) {
        din    := portWire p.WIDTH .unsigned inp.b
        hi_lim := portWire p.WIDTH .unsigned inp.hi_lim
      }

    -- [Comb] 对照 `assign any_clamped = flag_a | flag_b;`
    let any_clamped : wire 1 :=
      assign (fun t => (u_clamp_a.clamped t) ||| (u_clamp_b.clamped t))

    -- [Seq] 对照 `always @(posedge clk)`：带同步高有效复位与使能的双通道零扩展钳位和锁存
    let sum_q : reg (p.WIDTH + 1) :=
      always_posedge fun t prev_sum =>
        let ext_a : VVal .unsigned (p.WIDTH + 1) :=
          VVal.assignTo (p.WIDTH + 1) .unsigned ((0 : VVal .unsigned 1) ++ (u_clamp_a.dout t))
        let ext_b : VVal .unsigned (p.WIDTH + 1) :=
          VVal.assignTo (p.WIDTH + 1) .unsigned ((0 : VVal .unsigned 1) ++ (u_clamp_b.dout t))
        (inp.rst t) ?ᵥ (0 : VVal .unsigned (p.WIDTH + 1)) :
          ((inp.en t) ?ᵥ (ext_a + ext_b) : prev_sum)

    { any_clamped := any_clamped, sum_q := sum_q }

/-! ### 6 拍四态波形仿真互锁（与 `cases/minimal/rtl/tb_verify_all.v` 第 7 节逐拍一致） -/

#guard
  let stim : InputPorts {} := {
    rst    := Signal.ofList 0 [1, 0, 0, 0, 0, 0]
    en     := Signal.ofList 0 [0, 1, 1, 0, 1, 0]
    a      := Signal.ofList 0 [10, 30, 150, 200, 200, 100]
    b      := Signal.ofList 0 [20, 45, 40,  250, 250, 100]
    hi_lim := Signal.const 100
  }
  let out := rtl {} stim
  out.any_clamped 0 == 0 && out.sum_q 0 == VVal.allX 9 .unsigned &&
  out.any_clamped 1 == 0 && out.sum_q 1 == 0 &&
  out.any_clamped 2 == 1 && out.sum_q 2 == 75 &&
  out.any_clamped 3 == 1 && out.sum_q 3 == 140 &&
  out.any_clamped 4 == 1 && out.sum_q 4 == 140 &&
  out.any_clamped 5 == 0 && out.sum_q 5 == 200

end MinNestClampAcc
