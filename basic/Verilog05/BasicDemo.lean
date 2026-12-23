/-
  Verilog05.BasicDemo
  演示上层模块如何导入 `Verilog05.Basic`、通过 `open Verilog05` 打开命名空间、
  求值四态 Verilog 表达式，以及调用 `bv_decide` 完成全自动形式化定理证明。
-/
import Verilog05.Basic

open Verilog05

namespace Verilog05.Demo

-- 1. 1-bit 四态逻辑验证（确定 `0` 吸收 `x`，确定 `1` 吸收 `z`，`~z` 归一为 `x`）
#eval toString (Logic4.v0 &&& Logic4.vx)   -- 输出: "0"
#eval toString (Logic4.v1 ||| Logic4.vz)   -- 输出: "1"
#eval toString (~~~Logic4.vz)              -- 输出: "x"

-- 2. 在 `open Verilog05` 下直接表达多比特加法（对照 Verilog: `[7:0] a, b, c; c = a + b;`）
def sampleA : LogicVec 8 := 25
def sampleB : LogicVec 8 := 17
def sampleC : LogicVec 8 := sampleA + sampleB

#eval toString sampleC                     -- 输出: "8'b00101010" (十进制 42)

-- 3. 多比特四态向量中的 X 吸收 vs 算术 X 全向量传染
def partialX : LogicVec 4 := { val := 0b1000#4, xz := 0b0010#4 } -- 对照字面量 4'b10x0
def maskLow0 : LogicVec 4 := FourVec.ofBV 0b1100#4               -- 对照字面量 4'b1100

#eval toString partialX                    -- 输出: "4'b10x0"
#eval toString (partialX &&& maskLow0)     -- 输出: "4'b1000"（掩码中的 `0` 消除了未知位 `x`）
#eval toString (partialX + 1)              -- 输出: "4'bxxxx"（算术运算遇到任一 `x` 位将整条结果传染为 `x`）
#eval toString (FourVec.veq partialX 0)    -- 输出: "1'b0"（因最高位确定 `1 ≠ 0`，逻辑相等返回确定 `0` 而非 `x`）

-- 4. 对全部 4^8 种四态输入组合使用 `bv_decide` 进行全自动形式化证明
/-- 定理示例 1：与低四位全 0 掩码相与后，任意含 `x`/`z` 输入的低 4 位必然被清除为确定二值 `4'b0000`。 -/
theorem mask_clears_unknown_low_nibble (x : LogicVec 8) :
    ((x &&& FourVec.ofBV 0xF0#8).extractSlice 0 4) = (0 : LogicVec 4) := by
  rcases x with ⟨val, xz⟩
  ext1 <;> simp <;> bv_decide

/-- 定理示例 2：四态加法在全部四态输入空间上严格满足交换律。 -/
theorem add_comm_4state (a b : LogicVec 8) :
    a + b = b + a := by
  rcases a with ⟨av, ax⟩
  rcases b with ⟨bv, bx⟩
  ext1 <;> simp [BitVec.allOnes] <;> bv_decide

end Verilog05.Demo
