/-
  Verilog05.Basic.Logic4
  依据 IEEE Std 1364-2005 第 4.1 与 5.1.10 节：
  定义 1-bit 四态逻辑值 {0, 1, x, z} 及其标准单比特门级真值表原语。
-/

namespace Verilog05

/-- IEEE 1364-2005 1-bit 四态逻辑值：`0`（低电平）、`1`（高电平）、`x`（未知/冲突态）、`z`（高阻浮空态）。 -/
inductive Logic4 : Type where
  | v0 : Logic4
  | v1 : Logic4
  | vx : Logic4
  | vz : Logic4
  deriving DecidableEq, Repr, Inhabited

namespace Logic4

/-- 转换为对应的单字符表示（`0`、`1`、`x`、`z`）。 -/
def toChar : Logic4 → Char
  | v0 => '0'
  | v1 => '1'
  | vx => 'x'
  | vz => 'z'

instance : ToString Logic4 where
  toString b := String.singleton b.toChar

/-- 无冗余双比特双射编码 `(val, xz)`（零附加合法性不变量约束）：
    `0 ↦ (false, false)`，`1 ↦ (true, false)`，`x ↦ (false, true)`，`z ↦ (true, true)`。 -/
@[simp] def toPair : Logic4 → Bool × Bool
  | v0 => (false, false)
  | v1 => (true,  false)
  | vx => (false, true)
  | vz => (true,  true)

/-- `toPair` 的逆映射。 -/
@[simp] def ofPair : Bool × Bool → Logic4
  | (false, false) => v0
  | (true,  false) => v1
  | (false, true)  => vx
  | (true,  true)  => vz

/-- 证明 `ofPair` 和 `toPair` 是互为逆映射。 -/
@[simp] theorem ofPair_toPair (b : Logic4) : ofPair (toPair b) = b := by
  cases b <;> rfl

@[simp] theorem toPair_ofPair (p : Bool × Bool) : toPair (ofPair p) = p := by
  rcases p with ⟨_ | _, _ | _⟩ <;> rfl

/-- 判断该比特是否为确定的二值状态（`0` 或 `1`）。 -/
@[simp] def isTwoState : Logic4 → Bool
  | v0 | v1 => true
  | vx | vz => false

/-- IEEE 1364-2005 表 5-16：1-bit 按位非（`~`），输入 `z` 按 `x` 处理。 -/
@[simp] def bnot : Logic4 → Logic4
  | v0 => v1
  | v1 => v0
  | vx | vz => vx

/-- IEEE 1364-2005 表 5-12：1-bit 按位与（`&`），确定 `0` 对 `x` 和 `z` 具有吸收作用。 -/
@[simp] def band : Logic4 → Logic4 → Logic4
  | v0, _  => v0
  | _,  v0 => v0
  | v1, v1 => v1
  | _,  _  => vx

/-- IEEE 1364-2005 表 5-13：1-bit 按位或（`|`），确定 `1` 对 `x` 和 `z` 具有吸收作用。 -/
@[simp] def bor : Logic4 → Logic4 → Logic4
  | v1, _  => v1
  | _,  v1 => v1
  | v0, v0 => v0
  | _,  _  => vx

/-- IEEE 1364-2005 表 5-14：1-bit 按位异或（`^`），任一端为 `x`/`z` 时输出 `x`。 -/
@[simp] def bxor : Logic4 → Logic4 → Logic4
  | v0, v0 => v0
  | v0, v1 => v1
  | v1, v0 => v1
  | v1, v1 => v0
  | _,  _  => vx

/-- IEEE 1364-2005 表 5-15：1-bit 按位同或（`~^` / `^~`）。 -/
@[simp] def bxnor (a b : Logic4) : Logic4 :=
  bnot (bxor a b)

/-- IEEE 1364-2005 表 5-21：三目条件选择在条件为 `x`/`z` 时的单比特分支收敛规则
    （两分支同为确定 `0` 得 `0`，同为确定 `1` 得 `1`，其余一律归一化为 `x`）。 -/
@[simp] def muxMerge : Logic4 → Logic4 → Logic4
  | v0, v0 => v0
  | v1, v1 => v1
  | _,  _  => vx

/-- 多驱动普通 `wire` 线网决议函数（`z` 为浮空不驱动；`0` 与 `1` 强驱动冲突产生 `x`）。 -/
@[simp] def wireResolve : Logic4 → Logic4 → Logic4
  | vz, b  => b
  | a,  vz => a
  | v0, v0 => v0
  | v1, v1 => v1
  | _,  _  => vx

instance : Complement Logic4 := ⟨bnot⟩
instance : AndOp Logic4      := ⟨band⟩
instance : OrOp Logic4       := ⟨bor⟩
instance : XorOp Logic4      := ⟨bxor⟩

end Logic4

end Verilog05
