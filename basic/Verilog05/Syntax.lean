/-
  Verilog05.Syntax
  面向高可读性翻译的 Verilog-2005 风格运算符记号、自然高低位切片（`[hi:lo]`）与规约辅助谓词。
  所有自定义记号均采用 `scoped` 作用域限定在 `namespace Verilog05` 内，仅在 `open Verilog05` 后激活。
-/
import Verilog05.Logic

namespace Verilog05

/-! ### 1. 贴合 Verilog `[hi:lo]` 书写顺序的高可读位切片与位重复辅助原语 -/

namespace VVal

/-- 按 Verilog 原生降序写法 `x[hi:lo]` 提取切片（假定 `hi ≥ lo`，位宽为 `hi - lo + 1`，结果永远为 `.unsigned`）。 -/
@[simp] def sliceHiLo {s : Signedness} {w : Nat} (hi lo : Nat) (x : VVal s w) :
    VVal .unsigned (hi - lo + 1) :=
  x.slice lo (hi - lo + 1)

/-- 按 Verilog 原生写法 `x[k]` 提取常量第 `k` 位（1-bit `.unsigned`）。 -/
@[simp] def bitAt {s : Signedness} {w : Nat} (k : Nat) (x : VVal s w) : VVal .unsigned 1 :=
  x.bitConst k

/-- 按 Verilog 原生降序写法 `old[hi:lo] = rhs` 覆写局部区间。 -/
@[simp] def updateHiLo {s sr : Signedness} {w : Nat}
    (hi lo : Nat) (old : VVal s w) (rhs : VVal sr (hi - lo + 1)) : VVal s w :=
  old.updateSlice lo (hi - lo + 1) rhs

/-- 按 Verilog `old[k] = bitVal` 覆写单个常量位。 -/
@[simp] def updateBit {s sr : Signedness} {w : Nat}
    (k : Nat) (old : VVal s w) (rhs : VVal sr 1) : VVal s w :=
  old.updateSlice k 1 rhs

/-- 针对降序非零偏移声明向量（如 `wire [11:4] off_bus`，`declLo = 4`）的常量单比特选择 `off_bus[k]`：
    无任何依赖类型强转，直接映射到归一化 LSB 偏移 `k - declLo`。 -/
@[simp] def bitDescOff {s : Signedness} {w : Nat}
    (declLo k : Nat) (x : VVal s w) : VVal .unsigned 1 :=
  x.bitConst (k - declLo)

/-- 针对降序非零偏移声明向量（如 `wire [11:4] off_bus`，`declLo = 4`）的常量区间选择 `off_bus[hi:lo]`：
    位宽为 `hi - lo + 1`，归一化起点为 `lo - declLo`，零类型转换开销。 -/
@[simp] def sliceDescOff {s : Signedness} {w : Nat}
    (declLo hi lo : Nat) (x : VVal s w) : VVal .unsigned (hi - lo + 1) :=
  x.slice (lo - declLo) (hi - lo + 1)

/-- 针对大端升序声明向量（如 `wire [0:7] asc_bus`，`declRight = 7`，其中索引 `0` 为 MSB、索引 `7` 为 LSB）的常量单比特选择 `asc_bus[k]`：
    按 IEEE 1364-2005 第 4.2.1 节映射到归一化 LSB 偏移 `declRight - k`。 -/
@[simp] def bitAsc {s : Signedness} {w : Nat}
    (declRight k : Nat) (x : VVal s w) : VVal .unsigned 1 :=
  x.bitConst (declRight - k)

/-- 针对大端升序声明向量（如 `wire [0:7] asc_bus`，`declRight = 7`）的常量区间选择 `asc_bus[leftIdx:rightIdx]`（如 `asc_bus[0:3]` 取高 4 位）：
    位宽为 `rightIdx - leftIdx + 1`，归一化 LSB 起点为 `declRight - rightIdx`，原生兼容 `v05_decide`。 -/
@[simp] def sliceAsc {s : Signedness} {w : Nat}
    (declRight leftIdx rightIdx : Nat) (x : VVal s w) : VVal .unsigned (rightIdx - leftIdx + 1) :=
  x.slice (declRight - rightIdx) (rightIdx - leftIdx + 1)

/-- 提取底层确定值位平面 `BitVec w`（在二值假设 `isTwoState` 下即代表真实硬件二进制值，便于书写简洁规格定理）。 -/
@[simp] def valOf {s : Signedness} {w : Nat} (x : VVal s w) : BitVec w := x.vec.val

/-- 提取底层未知/高阻掩码平面 `BitVec w`（全 `0` 表示纯二值确定态）。 -/
@[simp] def xzOf {s : Signedness} {w : Nat} (x : VVal s w) : BitVec w := x.vec.xz

/-- 对应 Verilog 左值拼接解构赋值 `assign {hi_out, lo_out} = rhs;`：
    将宽度为 `hiW + loW` 的向量无损拆分为高位 `hiW` 比特与低位 `loW` 比特二元组。 -/
@[simp] def splitHiLo {s : Signedness} (hiW loW : Nat) (x : VVal s (hiW + loW)) :
    VVal .unsigned hiW × VVal .unsigned loW :=
  (x.slice loW hiW, x.slice 0 loW)

/-- 三操作数统一上下文位宽加法（精确对应 IEEE 1364-2005 `assign {cy, sum} = a + b + c_in;`：
    三个操作数统一扩展至外层目标上下文位宽 `ctxW` 后再相加，避免首步加法进位提前截断）。 -/
@[simp] def add3Ctx {s₁ s₂ s₃ : Signedness} {w₁ w₂ w₃ : Nat}
    (a : VVal s₁ w₁) (b : VVal s₂ w₂) (c : VVal s₃ w₃)
    (ctxW : Nat) : VVal (combineSign (combineSign s₁ s₂) s₃) ctxW :=
  -- 第 1 步：三操作数无符号传染（仅当 `a, b, c` 全为 `.signed` 时才在有符号域扩展）
  let cs := combineSign (combineSign s₁ s₂) s₃
  -- 第 2 步：统一求值位宽 `evalW = max(ctxW, w₁, w₂, w₃)`，使 `a + b` 的中间进位在加 `c` 之前绝不被提前截断
  let evalW := FourVec.maxW ctxW (FourVec.maxW w₁ (FourVec.maxW w₂ w₃))
  let res := VVal.add (VVal.add (a.resizeInCtx cs evalW) (b.resizeInCtx cs evalW)) (c.resizeInCtx cs evalW)
  ⟨res.vec.truncate ctxW⟩

end VVal

/-- 单比特四态复制 `{w{b}}`（流片 RTL 极高频构造，如 `{W{i_sub}}`、`{W{1'bx}}`、`{W{1'b1}}`）：
    利用 1-bit `signExtend w` 在四态双平面上精确复制 `0 / 1 / x / z`，直接返回 `VVal .unsigned w`（无 `1 * w` 类型转换负担，原生兼容 `bv_decide`！）。 -/
@[simp] def repBit {s : Signedness} (w : Nat) (b : VVal s 1) : VVal .unsigned w :=
  ⟨b.vec.signExtend w⟩

/-- 判断四态值在硬件布尔语义下是否为确定真（即至少含有一位确定 `1`）。 -/
@[simp] def isTrue {s : Signedness} {w : Nat} (v : VVal s w) : Bool :=
  let r := v.redOr.vec
  (r.xz == 0#1) && (r.val == 1#1)

/-- 判断四态值在硬件布尔语义下是否为确定假（即所有位均为确定 `0`）。 -/
@[simp] def isFalse {s : Signedness} {w : Nat} (v : VVal s w) : Bool :=
  let r := v.redOr.vec
  (r.xz == 0#1) && (r.val == 0#1)

/-! ### 2. Verilog-2005 风格 `scoped` 运算符与三目条件语法糖（`open Verilog05` 后自动生效） -/

-- 一元逻辑与全套 6 种归约算子（!, &, ~&, |, ~|, ^, ~^）
scoped prefix:75 "!ᵥ"   => VVal.lnot
scoped prefix:75 "&ᵥ"   => VVal.redAnd
scoped prefix:75 "~&ᵥ"  => VVal.redNand
scoped prefix:75 "|ᵥ"   => VVal.redOr
scoped prefix:75 "~|ᵥ"  => VVal.redNor
scoped prefix:75 "^ᵥ"   => VVal.redXor
scoped prefix:75 "~^ᵥ"  => VVal.redXnor

-- 二元按位同或算子（对照 Verilog `a ~^ b` / `a ^~ b`）
scoped infixl:58 " ^^^~ " => VVal.bxnor

-- 移位算子（支持左右异构位宽；优先级 64 严格低于 Lean 加减 `+ / -` 的 65，对齐 IEEE 1364-2005 表 5-4！）
scoped infixl:64 " <<ᵥ "  => VVal.shl
scoped infixl:64 " >>ᵥ "  => VVal.lshr
scoped infixl:64 " >>>ᵥ " => VVal.ashr

-- 关系与相等比较算子（严格满足 `< <= > >=` (63) > `== != === !==` (62) > 按位 `&&&` (60) / `^^^` (58) / `|||` (55)，与 IEEE 1364-2005 表 5-4 完全一致！）
scoped infix:63 " <ᵥ "   => VVal.lt
scoped infix:63 " <=ᵥ "  => VVal.le
scoped infix:63 " >ᵥ "   => VVal.gt
scoped infix:63 " >=ᵥ "  => VVal.ge
scoped infix:62 " ==ᵥ "  => VVal.eq
scoped infix:62 " !=ᵥ "  => VVal.ne
scoped infix:62 " ===ᵥ " => VVal.caseEq
scoped infix:62 " !==ᵥ " => VVal.caseNe

-- 二元逻辑与/或算子（左结合，对齐 IEEE 1364-2005 表 5-4）
scoped infixl:35 " &&ᵥ " => VVal.land
scoped infixl:30 " ||ᵥ " => VVal.lor

/-- 贴近 Verilog 三目条件表达式 `c ? t : f` 的高可读右结合语法糖：`c ?ᵥ t : f`（底层调用四态硬件精确的 `vif c t f`）。 -/
scoped syntax:25 term:26 " ?ᵥ " term " : " term:25 : term
scoped macro_rules
  | `($c:term ?ᵥ $t:term : $f:term) => `(vif $c $t $f)

/-- 贴近 Verilog 切片与位选择的高可读后缀记号（在 `open Verilog05` 后生效）：
    - `x⟦hi : lo⟧`  对应常量降序部分选择 `x[hi:lo]`
    - `x⟦k⟧`        对应常量单比特选择 `x[k]`
    - `x⟦base +: w⟧` 对应动态升序部分选择 `x[base +: w]`
    - `x⟦base -: w⟧` 对应动态降序部分选择 `x[base -: w]` -/
scoped syntax:max term:max "⟦" term " : " term "⟧" : term
scoped syntax:max term:max "⟦" term "⟧" : term
scoped syntax:max term:max "⟦" term " +: " term "⟧" : term
scoped syntax:max term:max "⟦" term " -: " term "⟧" : term

scoped macro_rules
  | `($x:term⟦$hi:term : $lo:term⟧)    => `(VVal.sliceHiLo $hi $lo $x)
  | `($x:term⟦$k:term⟧)                => `(VVal.bitAt $k $x)
  | `($x:term⟦$base:term +: $w:term⟧)  => `(VVal.plusSlice $w $x $base)
  | `($x:term⟦$base:term -: $w:term⟧)  => `(VVal.minusSlice $w $x $base)

end Verilog05
