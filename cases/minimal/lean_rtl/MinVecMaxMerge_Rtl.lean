/-
  MinVecMaxMerge_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/minimal/rtl/min_vec_max_merge.v` 模块内部逻辑。

  职责边界：
  - 仅 `import MinVecMaxMerge_Ports`；
  - 只包含硬件子 `def` 与固定名称的顶层实现 `def rtl`，**绝不掺杂任何规格命题或证明定理**。
-/
import MinVecMaxMerge_Ports

open Verilog05

namespace MinVecMaxMerge

/-- 【子 `def`】单通道无符号最大值选择器：
    对照 `wire [ELEM_W-1:0] elem_max = (elem1 >= elem2) ? elem1 : elem2;`。 -/
@[simp] def elem_max {w : parameter}
    (elem1 elem2 : VVal .unsigned w) : VVal .unsigned w :=
  (elem1 >=ᵥ elem2) ?ᵥ elem1 : elem2

/-- 【标准主 `def`】参数化向量逐元素最大值合并硬件实现：
    对照 `generate for (i = 0; i < N; i = i + 1)` 逐通道切片、调用 `elem_max` 并写回输出向量 `v3`。 -/
def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let v3 : wire (p.N * p.ELEM_W) :=
      assign fun t =>
        generateFold p.N (0 : VVal .unsigned (p.N * p.ELEM_W))
          (fun (i : genvar) (acc : VVal .unsigned (p.N * p.ELEM_W)) =>
            let idx   := i.toNat
            let elem1 := VVal.slice (idx * p.ELEM_W) p.ELEM_W (inp.v1 t)
            let elem2 := VVal.slice (idx * p.ELEM_W) p.ELEM_W (inp.v2 t)
            let emax  := elem_max elem1 elem2
            VVal.updateSlice (idx * p.ELEM_W) p.ELEM_W acc emax)
    { v3 := v3 }

/-! ### 3 拍波形仿真自检（与 `cases/minimal/rtl/tb_verify_all.v` 互锁） -/

#guard
  let stim : InputPorts { N := 4, ELEM_W := 8 } := {
    v1 := Signal.ofList 0 [0x10503080, 0xff007f01, 0x12345678]
    v2 := Signal.ofList 0 [0x2040307f, 0x00ff8002, 0x12345678]
  }
  let out := rtl { N := 4, ELEM_W := 8 } stim
  out.v3 0 == (0x20503080 : VVal .unsigned 32) &&
  out.v3 1 == (0xffff8002 : VVal .unsigned 32) &&
  out.v3 2 == (0x12345678 : VVal .unsigned 32)

end MinVecMaxMerge
