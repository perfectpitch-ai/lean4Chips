/-
  MinimalCases.MinVecMaxMerge
  极简验证模块 6（`Lean-RTL` 纯硬件实现层）：对照 `cases/minimal/rtl/min_vec_max_merge.v`。

  架构分工验证：
  - 本文件属于 `minimal/lean_rtl/`，**只存放硬件计算定义（`def` 与子 `def`），不掺杂任何规格或证明定理**；
  - 对应的规格定义（`def ... : Inputs → Outputs → Prop`）、辅助小定理与最终正确性证明
    统一存放在 `cases/minimal/lean_spec/MinVecMaxMergeSpec.lean` 中。
-/
import Verilog05.Prelude

open Verilog05

namespace MinimalCases.MinVecMaxMerge

/-! ### 1. 参数化输入输出信号束（长度 `N`，单元素位宽 `ELEM_W`） -/

structure VecMaxIn (N : parameter := 4) (ELEM_W : parameter := 8) where
  v1 : wire (N * ELEM_W)
  v2 : wire (N * ELEM_W)

structure VecMaxOut (N : parameter := 4) (ELEM_W : parameter := 8) where
  v3 : wire (N * ELEM_W)

/-! ### 2. 子 `def` 与顶层 `Lean-RTL` `def` -/

/-- 【子 `def`】单通道无符号最大值选择器：对照 `wire [ELEM_W-1:0] elem_max = (elem1 >= elem2) ? elem1 : elem2;`。 -/
@[simp] def elem_max {ELEM_W : parameter}
    (elem1 elem2 : VVal .unsigned ELEM_W) : VVal .unsigned ELEM_W :=
  (elem1 >=ᵥ elem2) ?ᵥ elem1 : elem2

/-- 【主 `Lean-RTL` `def`】长度为 `N` 的向量逐元素最大值合并模块：
    对照 `generate for (i = 0; i < N; i = i + 1)` 依次切片第 `i` 个元素、调用子 `def` `elem_max` 并写回对应输出通道。 -/
def min_vec_max_merge (N : parameter := 4) (ELEM_W : parameter := 8) :
    Module (VecMaxIn N ELEM_W) (VecMaxOut N ELEM_W) :=
  Module.mk fun inp =>
    let v3 : wire (N * ELEM_W) :=
      assign fun t =>
        generateFold N (0 : VVal .unsigned (N * ELEM_W))
          (fun (i : genvar) (acc : VVal .unsigned (N * ELEM_W)) =>
            let idx   := i.toNat
            let elem1 := VVal.slice (idx * ELEM_W) ELEM_W (inp.v1 t)
            let elem2 := VVal.slice (idx * ELEM_W) ELEM_W (inp.v2 t)
            let emax  := elem_max elem1 elem2
            VVal.updateSlice (idx * ELEM_W) ELEM_W acc emax)
    { v3 := v3 }

/-! ### 3. 3 拍波形仿真自检（与 `tb_verify_all.v` 互锁） -/

#guard
  let stim : VecMaxIn 4 8 := {
    v1 := Signal.ofList 0 [0x10503080, 0xff007f01, 0x12345678]
    v2 := Signal.ofList 0 [0x2040307f, 0x00ff8002, 0x12345678]
  }
  let out := min_vec_max_merge 4 8 stim
  out.v3 0 == (0x20503080 : VVal .unsigned 32) &&
  out.v3 1 == (0xffff8002 : VVal .unsigned 32) &&
  out.v3 2 == (0x12345678 : VVal .unsigned 32)

end MinimalCases.MinVecMaxMerge
