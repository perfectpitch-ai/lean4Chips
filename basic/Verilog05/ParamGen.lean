/-
  Verilog05.ParamGen
  第 5 阶段（Parameter & Generate Layer）：
  提供面向参数化 IP、常量幂运算（`2**LEVELS`）、二维解包线网/寄存器数组（`wire [W-1:0] arr [0:N-1]`）
  以及 `generate if / case` 结构的简洁组合子（`generate for` 见 `Verilog05.Logic.Combinational`）。
-/
import Verilog05.Module

namespace Verilog05

/-- Verilog 常量参数幂运算 `base ** exp`（如 `priority_encoder` 中的 `parameter W = 2**LEVELS`）。 -/
@[simp] def vpow (base exp : Nat) : Nat := base ^ exp

/-- 编译期条件生成选择 `generate if (cond) ... else ...`（当两分支具有同一端口/状态签名时直接内联选择）。 -/
@[simp] def generateIf {α : Type} (cond : Bool) (thenBranch elseBranch : α) : α :=
  if cond then thenBranch else elseBranch

/-- 编译期多分支生成选择 `generate case (PARAM) ... endcase`。 -/
@[simp] def generateCase {κ α : Type} [BEq κ] (sel : κ) : List (κ × α) → α → α
  | [], defaultBranch => defaultBranch
  | (k, branch) :: rest, defaultBranch =>
    if sel == k then branch else generateCase sel rest defaultBranch

/-- 解包定长硬件数组 `UnpackedArray N α`（对应 Verilog 二维线网/寄存器组 `wire [W-1:0] stage [0:N-1]`），
    底层使用全函数 `Nat → α` 表达，便于无越界证明负担地进行编译期 `generate for` 逐级递推构造，
    并在具体索引下由 `simp` 直接归约消去函数抽象！ -/
abbrev UnpackedArray (_len : Nat) (α : Type) : Type := Nat → α

namespace UnpackedArray

/-- 用默认值初始化解包数组。 -/
@[simp] def init {n : Nat} {α : Type} (defaultVal : α) : UnpackedArray n α :=
  fun _ => defaultVal

/-- 在编译期索引 `idx : Nat` 处更新解包数组元素（对应 `generate for` 中 `assign arr[l] = ...`）。 -/
@[simp] def setAt {n : Nat} {α : Type} (arr : UnpackedArray n α) (idx : Nat) (v : α) :
    UnpackedArray n α :=
  fun i => if i == idx then v else arr i

/-- 读取索引 `idx : Nat` 处的元素。 -/
@[simp] def getAt {n : Nat} {α : Type} (arr : UnpackedArray n α) (idx : Nat) : α :=
  arr idx

end UnpackedArray

end Verilog05
