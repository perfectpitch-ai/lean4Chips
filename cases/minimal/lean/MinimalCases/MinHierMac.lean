/-
  MinimalCases.MinHierMac
  极简模块嵌套验证用例 5（Phase 4 层次化例化验证）：对照 `cases/minimal/verilog/min_hier_mac.v`。
  同时演示高可读 `Syntax` 记号（`c ?ᵥ t : f`、`==ᵥ`）、`VModule` 父子模块嵌套组合、端口连接适配器 `portConn`
  以及专用自动证明策略 `v05_decide`！
-/
import Verilog05.Prelude

open Verilog05

namespace MinimalCases.MinHierMac

/-! ### 1. 子模块 `min_child_scaled_add` -/

structure ChildIn where
  scale_x2 : VVal .unsigned 1
  sample   : VVal .unsigned 8

structure ChildOut where
  scaled   : VVal .unsigned 9

/-- 对照子模块 `min_child_scaled_add`（纯组合 `VModule.mkComb`）。 -/
def min_child_scaled_add : VModule ChildIn Unit ChildOut :=
  VModule.mkComb fun inp =>
    -- 对照: assign scaled = scale_x2 ? {sample, 1'b0} : {1'b0, sample};
    let s_shl : VVal .unsigned 9 := inp.sample ++ (0 : VVal .unsigned 1)
    let s_raw : VVal .unsigned 9 := (0 : VVal .unsigned 1) ++ inp.sample
    { scaled := inp.scale_x2 ?ᵥ s_shl : s_raw }

/-! ### 2. 顶层父模块 `min_hier_mac`（内嵌例化 `u_scaler`） -/

structure MacIn where
  rst      : VVal .unsigned 1
  en       : VVal .unsigned 1
  scale_x2 : VVal .unsigned 1
  sample   : VVal .unsigned 8

/-- 父模块状态：聚合父模块自身寄存器 `acc` 与子模块实例 `u_scaler` 的状态。 -/
structure MacState where
  acc      : VVal .unsigned 12
  u_scaler : Unit
  deriving DecidableEq, Repr

instance : HasInitX MacState where
  initX := { acc := HasInitX.initX, u_scaler := () }

structure MacOut where
  cur_step : VVal .unsigned 9
  acc      : VVal .unsigned 12
  deriving DecidableEq, Repr

/-- 对照顶层父模块 `min_hier_mac`：展示子模块例化与端口适配的清晰对应结构。 -/
def min_hier_mac : VModule MacIn MacState MacOut :=
  VModule.mkSeq fun s inp =>
    -- 对照: min_child_scaled_add u_scaler (.scale_x2(scale_x2), .sample(sample), .scaled(child_out));
    let (next_u, u_out) := min_child_scaled_add.eval s.u_scaler
      { scale_x2 := portConn 1 .unsigned inp.scale_x2
        sample   := portConn 8 .unsigned inp.sample }
    let child_out : VVal .unsigned 9 := portConn 9 .unsigned u_out.scaled

    -- 对照: always @(posedge clk) if (rst) acc <= 12'd0; else if (en) acc <= acc + {3'b000, child_out};
    let ext_child : VVal .unsigned 12 := (0 : VVal .unsigned 3) ++ child_out
    let next_acc  : VVal .unsigned 12 :=
      inp.rst ?ᵥ (0 : VVal .unsigned 12) :
        (inp.en ?ᵥ (s.acc + ext_child) : s.acc)

    ( { acc := next_acc, u_scaler := next_u },
      { cur_step := child_out, acc := s.acc } )

/-! ### 3. 信号流运行波形验证 -/

def tb_in : Signal MacIn := Signal.ofList { rst := 0, en := 0, scale_x2 := 0, sample := 0 }
  [ { rst := 1, en := 0, scale_x2 := 0, sample := 0  },
    { rst := 0, en := 1, scale_x2 := 0, sample := 10 },
    { rst := 0, en := 1, scale_x2 := 1, sample := 25 },
    { rst := 0, en := 0, scale_x2 := 1, sample := 99 },
    { rst := 0, en := 1, scale_x2 := 0, sample := 5  } ]

def tb_out : Signal MacOut := min_hier_mac.run tb_in

#eval IO.println <| Signal.renderWaveTable 6
  [ ("rst",      fun t => toString (tb_in t).rst),
    ("en",       fun t => toString (tb_in t).en),
    ("scale_x2", fun t => toString (tb_in t).scale_x2),
    ("sample",   fun t => toString (tb_in t).sample),
    ("cur_step", fun t => toString (tb_out t).cur_step),
    ("acc",      fun t => toString (tb_out t).acc) ]

/-! ### 4. 跨层次模块功能精确等价定理（由 `v05_decide` 一键证明！） -/

/-- 定理：在任意非复位使能拍（`rst = 0, en = 1`）且输入与当前累加器均为二值确定态时，
    父模块下一拍累加值严格等于 `s.acc + (if scale_x2 == 1 then 2 * sample else sample)`（12 位精确算术）。 -/
theorem hier_mac_step_spec (s : MacState) (inp : MacIn)
    (h_acc2 : s.acc.isTwoState = true)
    (h_sc2  : inp.scale_x2.isTwoState = true)
    (h_sm2  : inp.sample.isTwoState = true)
    (h_nrst : inp.rst = 0)
    (h_en   : inp.en = 1) :
    let s' := min_hier_mac.step s inp
    s'.acc.isTwoState = true ∧
    s'.acc.valOf =
      s.acc.valOf +
        (bif inp.scale_x2.valOf == 1#1
         then (inp.sample.valOf.zeroExtend 12) * 2#12
         else (inp.sample.valOf.zeroExtend 12)) := by
  rcases s with ⟨⟨⟨av, ax⟩⟩, ⟨⟩⟩
  rcases inp with ⟨rst, en, ⟨⟨scv, scx⟩⟩, ⟨⟨smv, smx⟩⟩⟩
  subst h_nrst; subst h_en
  dsimp [min_hier_mac, min_child_scaled_add] at *
  v05_decide

end MinimalCases.MinHierMac
