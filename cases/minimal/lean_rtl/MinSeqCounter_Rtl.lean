/-
  MinSeqCounter_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/minimal/rtl/min_seq_counter.v` 模块内部逻辑（零规格、零定理）。
-/
import MinSeqCounter_Ports

open Verilog05

namespace MinSeqCounter

/-- 对照 `module min_seq_counter #(parameter WIDTH = 4)`：
    带同步高有效复位、并行加载与饱和上限保护的无符号计数器。 -/
def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    -- [Seq] 对照 `always @(posedge clk)`（未带声明初值，上电第 0 拍为全 `'bx`）
    let count : reg p.WIDTH :=
      always_posedge fun t prev_cnt =>
        let at_lim_cur : VVal .unsigned 1 := prev_cnt >=ᵥ (inp.limit t)
        let step_one   : VVal .unsigned p.WIDTH :=
          VVal.assignTo p.WIDTH .unsigned
            ((0 : VVal .unsigned (p.WIDTH - 1)) ++ (1 : VVal .unsigned 1))
        let on_en      : VVal .unsigned p.WIDTH :=
          (!ᵥ at_lim_cur) ?ᵥ (prev_cnt + step_one) : (inp.limit t)
        (inp.rst t) ?ᵥ (0 : VVal .unsigned p.WIDTH) :
          ((inp.load t) ?ᵥ (inp.load_val t) :
            ((inp.en t) ?ᵥ on_en : prev_cnt))

    -- [Comb] 对照 `assign at_limit = (count >= limit);`
    let at_limit : wire 1 :=
      assign (fun t => (count t) >=ᵥ (inp.limit t))

    { count := count, at_limit := at_limit }

/-! ### 8 拍四态波形仿真互锁（与 `cases/minimal/rtl/tb_verify_all.v` 逐拍一致） -/

#guard
  let stim : InputPorts {} := {
    rst      := Signal.ofList 0 [1, 0, 0, 0, 0, 0, 0, 0]
    en       := Signal.ofList 0 [0, 1, 1, 1, 1, 0, 1, 1]
    load     := Signal.ofList 0 [0, 0, 0, 0, 0, 1, 0, 0]
    load_val := Signal.ofList 0 [0, 0, 0, 0, 0, 1, 0, 0]
    limit    := Signal.const 3
  }
  let out := rtl {} stim
  out.count 0 == VVal.allX 4 .unsigned && out.at_limit 0 == VVal.allX 1 .unsigned &&
  out.count 1 == 0 && out.at_limit 1 == 0 &&
  out.count 2 == 1 && out.at_limit 2 == 0 &&
  out.count 3 == 2 && out.at_limit 3 == 0 &&
  out.count 4 == 3 && out.at_limit 4 == 1 &&
  out.count 5 == 3 && out.at_limit 5 == 1 &&
  out.count 6 == 1 && out.at_limit 6 == 0 &&
  out.count 7 == 2 && out.at_limit 7 == 0

end MinSeqCounter
