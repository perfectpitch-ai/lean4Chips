/-
  Verilog05.Basic.VVal
  携带编译期有符号性（`signed` / `unsigned`）与位宽参数的 Verilog 数据值层 `VVal`，
  实现 IEEE 1364-2005 第 5.4/5.5 节的上下文位宽拉伸与无符号传染规则，
  并定义保留 Verilog 原名的核心辅助类型：`integer`、`genvar`、`parameter`、`localparam` 与 `clog2`。
-/
import Verilog05.Basic.Ops

namespace Verilog05

/-- Verilog 表达式与线网/变量的有符号性标签。 -/
inductive Signedness : Type where
  | unsigned : Signedness
  | signed   : Signedness
  deriving DecidableEq, Repr, Inhabited

/-- 携带符号属性 `s` 与位宽 `w` 的四态 Verilog 数据值。 -/
@[ext]
structure VVal (s : Signedness) (w : Nat) : Type where
  vec : FourVec w
  deriving DecidableEq, Repr, Inhabited

namespace VVal

/-! ### 1. 构造、渲染与符号类型转换（`$signed` / `$unsigned`） -/

@[simp] def ofFourVec {s : Signedness} {w : Nat} (v : FourVec w) : VVal s w := ⟨v⟩

@[simp] def ofBV {s : Signedness} {w : Nat} (v : BitVec w) : VVal s w := ⟨FourVec.ofBV v⟩

/-- 按二补数将有符号整数 `Int` 编码为确定二值 `VVal s w`（常用于 `integer` 常量与有符号字面量 `-8'sd5`）。 -/
@[simp] def ofInt (w : Nat) (s : Signedness := .signed) (i : Int) : VVal s w :=
  ⟨FourVec.ofBV (BitVec.ofInt w i)⟩

/-- 解析无符号二进制四态字面量字符串（如 `VVal.ofBinStr 4 "1???"` 对照 `4'b1???`）。 -/
def ofBinStr (w : Nat) (str : String) : VVal .unsigned w :=
  ⟨FourVec.ofBinStr w str⟩

/-- 解析有符号二进制四态字面量字符串（如 `VVal.ofSBinStr 8 "000010x0"` 对照 `8'sb000010x0`）。 -/
def ofSBinStr (w : Nat) (str : String) : VVal .signed w :=
  ⟨FourVec.ofBinStr w str⟩

@[simp] def allX (w : Nat) (s : Signedness := .unsigned) : VVal s w := ⟨FourVec.allX w⟩
@[simp] def allZ (w : Nat) (s : Signedness := .unsigned) : VVal s w := ⟨FourVec.allZ w⟩
@[simp] def allOnes (w : Nat) (s : Signedness := .unsigned) : VVal s w := ⟨FourVec.allOnes w⟩

@[simp] def isTwoState {s : Signedness} {w : Nat} (x : VVal s w) : Bool := x.vec.isTwoState

instance {s : Signedness} {w n : Nat} : OfNat (VVal s w) n where
  ofNat := ⟨OfNat.ofNat n⟩

@[simp] theorem ofNat_vec_val {s : Signedness} {w n : Nat} :
    (no_index (OfNat.ofNat n) : VVal s w).vec.val = BitVec.ofNat w n := rfl

@[simp] theorem ofNat_vec_xz {s : Signedness} {w n : Nat} :
    (no_index (OfNat.ofNat n) : VVal s w).vec.xz = 0#w := rfl

instance {s : Signedness} {w : Nat} : ToString (VVal s w) where
  toString x :=
    match s with
    | .unsigned => toString x.vec
    | .signed   =>
      let bits := (List.range w).reverse.map fun i => (x.vec.getBit i).toChar
      s!"{w}'sb{String.ofList bits}"

/-- 对应系统函数 `$signed(x)`：保持位宽与底层四态比特不变，强制将符号属性置为 `.signed`。 -/
@[simp] def toSigned {s : Signedness} {w : Nat} (x : VVal s w) : VVal .signed w := ⟨x.vec⟩

/-- 对应系统函数 `$unsigned(x)`：保持位宽与底层四态比特不变，强制将符号属性置为 `.unsigned`。 -/
@[simp] def toUnsigned {s : Signedness} {w : Nat} (x : VVal s w) : VVal .unsigned w := ⟨x.vec⟩

@[simp] def castWidth {s : Signedness} {w₁ w₂ : Nat} (h : w₁ = w₂) (x : VVal s w₁) : VVal s w₂ :=
  ⟨x.vec.cast h⟩

/-! ### 2. IEEE 1364-2005 无符号传染律与上下文位宽扩展 / 赋值转换 -/

/-- IEEE 1364-2005 第 5.5.1 节无符号传染规则：仅当双侧均为 `.signed` 时结果才为 `.signed`。 -/
@[simp] def combineSign : Signedness → Signedness → Signedness
  | .signed, .signed => .signed
  | _,       _       => .unsigned

/-- 按给定上下文符号 `ctxSign` 将操作数扩展或截断至上下文宽度 `targetW`。 -/
@[simp] def resizeInCtx {s : Signedness} {w : Nat}
    (ctxSign : Signedness) (targetW : Nat) (x : VVal s w) : VVal ctxSign targetW :=
  match ctxSign with
  | .unsigned => ⟨x.vec.zeroExtend targetW⟩
  | .signed   => ⟨x.vec.signExtend targetW⟩

/-- IEEE 1364-2005 第 5.5.3 节赋值转换规则（`lhs = rhs` 或 `lhs <= rhs`）：
    扩展方式**仅取决于 `rhs` 自身的符号性 `sr`**（与 `lhs` 的符号标签 `targetS` 无关！），调整至 `targetW` 后存入 `targetS`。 -/
@[simp] def assignTo {sr : Signedness} {wr : Nat}
    (targetW : Nat) (targetS : Signedness := .unsigned) (rhs : VVal sr wr) : VVal targetS targetW :=
  match sr with
  | .unsigned => ⟨rhs.vec.zeroExtend targetW⟩
  | .signed   => ⟨rhs.vec.signExtend targetW⟩

/-- 同位宽、同符号下的连续赋值转换 `assignTo w s x` 严格为恒等映射
    （在证明中自动消去同宽 `assign` 与 `portWire` 产生的无损扩展包装，避免多层组合线网叠加冗余 `setWidth`）。 -/
@[simp] theorem assignTo_self {s : Signedness} {w : Nat} (x : VVal s w) :
    VVal.assignTo w s x = x := by
  rcases x with ⟨⟨v, xz⟩⟩
  cases s <;> simp [assignTo, FourVec.zeroExtend, FourVec.signExtend]

/-! ### 3. 同位宽同符号算术与按位运算符实例（其中除法与取余依据 `Signedness` 自动选择有符号/无符号实现） -/

@[simp] def bnot {s : Signedness} {w : Nat} (a : VVal s w) : VVal s w := ⟨a.vec.bnot⟩
@[simp] def band {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w := ⟨a.vec.band b.vec⟩
@[simp] def bor  {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w := ⟨a.vec.bor  b.vec⟩
@[simp] def bxor {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w := ⟨a.vec.bxor b.vec⟩
@[simp] def bxnor {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w := ⟨a.vec.bxnor b.vec⟩

@[simp] def neg {s : Signedness} {w : Nat} (a : VVal s w) : VVal s w := ⟨a.vec.neg⟩
@[simp] def add {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w := ⟨a.vec.add b.vec⟩
@[simp] def sub {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w := ⟨a.vec.sub b.vec⟩
@[simp] def mul {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w := ⟨a.vec.mul b.vec⟩

@[simp] def div {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w :=
  match s with
  | .unsigned => ⟨a.vec.udiv b.vec⟩
  | .signed   => ⟨a.vec.sdiv b.vec⟩

@[simp] def rem {s : Signedness} {w : Nat} (a b : VVal s w) : VVal s w :=
  match s with
  | .unsigned => ⟨a.vec.urem b.vec⟩
  | .signed   => ⟨a.vec.srem b.vec⟩

instance {s : Signedness} {w : Nat} : Complement (VVal s w) := ⟨bnot⟩
instance {s : Signedness} {w : Nat} : AndOp (VVal s w)      := ⟨band⟩
instance {s : Signedness} {w : Nat} : OrOp (VVal s w)       := ⟨bor⟩
instance {s : Signedness} {w : Nat} : XorOp (VVal s w)      := ⟨bxor⟩
instance {s : Signedness} {w : Nat} : Neg (VVal s w)        := ⟨neg⟩
instance {s : Signedness} {w : Nat} : Add (VVal s w)        := ⟨add⟩
instance {s : Signedness} {w : Nat} : Sub (VVal s w)        := ⟨sub⟩
instance {s : Signedness} {w : Nat} : Mul (VVal s w)        := ⟨mul⟩
instance {s : Signedness} {w : Nat} : Div (VVal s w)        := ⟨div⟩
instance {s : Signedness} {w : Nat} : Mod (VVal s w)        := ⟨rem⟩

@[simp] theorem bnot_eq {s : Signedness} {w : Nat} (a : VVal s w) : ~~~a = bnot a := rfl
@[simp] theorem band_eq {s : Signedness} {w : Nat} (a b : VVal s w) : a &&& b = band a b := rfl
@[simp] theorem bor_eq  {s : Signedness} {w : Nat} (a b : VVal s w) : a ||| b = bor a b := rfl
@[simp] theorem bxor_eq {s : Signedness} {w : Nat} (a b : VVal s w) : a ^^^ b = bxor a b := rfl
@[simp] theorem neg_eq  {s : Signedness} {w : Nat} (a : VVal s w) : -a = neg a := rfl
@[simp] theorem add_eq  {s : Signedness} {w : Nat} (a b : VVal s w) : a + b = add a b := rfl
@[simp] theorem sub_eq  {s : Signedness} {w : Nat} (a b : VVal s w) : a - b = sub a b := rfl
@[simp] theorem mul_eq  {s : Signedness} {w : Nat} (a b : VVal s w) : a * b = mul a b := rfl
@[simp] theorem div_eq  {s : Signedness} {w : Nat} (a b : VVal s w) : a / b = div a b := rfl
@[simp] theorem rem_eq  {s : Signedness} {w : Nat} (a b : VVal s w) : a % b = rem a b := rfl

/-! ### 4. 支持跨位宽/跨符号自动对齐的上下文算术、移位、比较与切片原语 -/

/-- 带外层目标上下文位宽 `ctxW` 的异构加法（例如 `wire [8:0] sum = a_8 + b_8;` 取 `ctxW := 9` 自动保留进位！）。 -/
@[simp] def addCtx {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : VVal s₁ w₁) (b : VVal s₂ w₂)
    (ctxW : Nat := FourVec.maxW w₁ w₂) : VVal (combineSign s₁ s₂) ctxW :=
  -- 第 1 步：由 IEEE 1364-2005 无符号传染律确定求值符号 `cs`（任一端无符号则整体按无符号零扩展）
  let cs := combineSign s₁ s₂
  -- 第 2 步：确定内部求值宽度 `evalW = max(ctxW, w₁, w₂)`（即使外层左值 `ctxW` 比操作数窄，也必须先在最大操作数宽度下求值再截断）
  let evalW := FourVec.maxW ctxW (FourVec.maxW w₁ w₂)
  -- 第 3 步：直接调用 `VVal.add`（避免多态类型类字典阻碍 `simp`），最后截断至外层目标宽度 `ctxW`
  let res := VVal.add (a.resizeInCtx cs evalW) (b.resizeInCtx cs evalW)
  ⟨res.vec.truncate ctxW⟩

/-- 带外层目标上下文位宽 `ctxW` 的异构减法。 -/
@[simp] def subCtx {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : VVal s₁ w₁) (b : VVal s₂ w₂)
    (ctxW : Nat := FourVec.maxW w₁ w₂) : VVal (combineSign s₁ s₂) ctxW :=
  let cs := combineSign s₁ s₂
  let evalW := FourVec.maxW ctxW (FourVec.maxW w₁ w₂)
  let res := VVal.sub (a.resizeInCtx cs evalW) (b.resizeInCtx cs evalW)
  ⟨res.vec.truncate ctxW⟩

/-- 带外层目标上下文位宽 `ctxW` 的异构乘法。 -/
@[simp] def mulCtx {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : VVal s₁ w₁) (b : VVal s₂ w₂)
    (ctxW : Nat := FourVec.maxW w₁ w₂) : VVal (combineSign s₁ s₂) ctxW :=
  let cs := combineSign s₁ s₂
  let evalW := FourVec.maxW ctxW (FourVec.maxW w₁ w₂)
  let res := VVal.mul (a.resizeInCtx cs evalW) (b.resizeInCtx cs evalW)
  ⟨res.vec.truncate ctxW⟩

/-- 带外层目标上下文位宽 `ctxW` 的异构除法（例如 `wire signed [8:0] q = (-8'sd128) / (-8'sd1);` 在 9 位有符号上下文求值得 `+128`）。 -/
@[simp] def divCtx {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : VVal s₁ w₁) (b : VVal s₂ w₂)
    (ctxW : Nat := FourVec.maxW w₁ w₂) : VVal (combineSign s₁ s₂) ctxW :=
  let cs := combineSign s₁ s₂
  let evalW := FourVec.maxW ctxW (FourVec.maxW w₁ w₂)
  let res := VVal.div (a.resizeInCtx cs evalW) (b.resizeInCtx cs evalW)
  ⟨res.vec.truncate ctxW⟩

/-- 带外层目标上下文位宽 `ctxW` 的异构取余。 -/
@[simp] def remCtx {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : VVal s₁ w₁) (b : VVal s₂ w₂)
    (ctxW : Nat := FourVec.maxW w₁ w₂) : VVal (combineSign s₁ s₂) ctxW :=
  let cs := combineSign s₁ s₂
  let evalW := FourVec.maxW ctxW (FourVec.maxW w₁ w₂)
  let res := VVal.rem (a.resizeInCtx cs evalW) (b.resizeInCtx cs evalW)
  ⟨res.vec.truncate ctxW⟩

/-- 逻辑左移（`a << sh` / `a <<< sh`，右操作数 `sh` 自决定且忽略符号）。 -/
@[simp] def shl {sa ssh : Signedness} {w m : Nat} (a : VVal sa w) (sh : VVal ssh m) : VVal sa w :=
  ⟨a.vec.shl sh.vec⟩

/-- 逻辑右移（`a >> sh`，无论 `a` 是否有符号，高位永远补确定 `0`）。 -/
@[simp] def lshr {sa ssh : Signedness} {w m : Nat} (a : VVal sa w) (sh : VVal ssh m) : VVal sa w :=
  ⟨a.vec.ushr sh.vec⟩

/-- 算术右移（`a >>> sh`）：仅当 `a` 为 `.signed` 时复制符号位，为 `.unsigned` 时按标准退化为逻辑右移。 -/
@[simp] def ashr {sa ssh : Signedness} {w m : Nat} (a : VVal sa w) (sh : VVal ssh m) : VVal sa w :=
  match sa with
  | .unsigned => ⟨a.vec.ushr sh.vec⟩
  | .signed   => ⟨a.vec.sshr sh.vec⟩

/-- 拼接 `{msb, lsb}`：按 IEEE 1364-2005 第 5.5.1 节，拼接结果**永远是 `.unsigned`**！ -/
@[simp] def append {s₁ s₂ : Signedness} {n m : Nat}
    (msb : VVal s₁ n) (lsb : VVal s₂ m) : VVal .unsigned (n + m) :=
  ⟨msb.vec ++ lsb.vec⟩

instance {s₁ s₂ : Signedness} {n m : Nat} :
    HAppend (VVal s₁ n) (VVal s₂ m) (VVal .unsigned (n + m)) where
  hAppend := append

@[simp] theorem append_eq {s₁ s₂ : Signedness} {n m : Nat} (a : VVal s₁ n) (b : VVal s₂ m) :
    @HAppend.hAppend (VVal s₁ n) (VVal s₂ m) (VVal .unsigned (no_index (n + m))) inferInstance a b = append a b := rfl

/-- 重复 `{k{a}}`：结果永远是 `.unsigned`。 -/
@[simp] def replicate {s : Signedness} {w : Nat} (k : Nat) (a : VVal s w) : VVal .unsigned (w * k) :=
  ⟨a.vec.replicate k⟩

/-- 静态常量部分选择 `a[start + len - 1 : start]`：结果**永远是 `.unsigned`**（哪怕 `a` 为 `signed`！）。 -/
@[simp] def slice {s : Signedness} {w : Nat} (start len : Nat) (a : VVal s w) : VVal .unsigned len :=
  ⟨a.vec.extractSlice start len⟩

/-- 单比特选择 `a[idx]`：结果永远为 1-bit `.unsigned`（严格区分无符号索引与有符号负索引 `< 0` 越界产 `'bx`）。 -/
@[simp] def bit {sa si : Signedness} {w m : Nat} (a : VVal sa w) (idx : VVal si m) : VVal .unsigned 1 :=
  match si with
  | .unsigned => ⟨a.vec.selectBit idx.vec⟩
  | .signed   => ⟨a.vec.selectBitSigned idx.vec⟩

/-- 常量索引单比特选择 `a[k]`。 -/
@[simp] def bitConst {s : Signedness} {w : Nat} (k : Nat) (a : VVal s w) : VVal .unsigned 1 :=
  ⟨a.vec.extractSlice k 1⟩

/-- 动态 `+:` 切片 `a[base +: len]`（结果永远为 `.unsigned`；当 `base` 为 `.signed` 负数时精确按负数偏移越界补 `'bx`）。 -/
@[simp] def plusSlice {sa sb : Signedness} {w m : Nat}
    (len : Nat) (a : VVal sa w) (base : VVal sb m) : VVal .unsigned len :=
  match sb with
  | .unsigned => ⟨a.vec.extractPlusSlice len base.vec⟩
  | .signed   => ⟨a.vec.extractPlusSliceSigned len base.vec⟩

/-- 动态 `-:` 切片 `a[base -: len]`（结果永远为 `.unsigned`；当 `base` 为 `.signed` 负数时全部越界返回 `'bx`）。 -/
@[simp] def minusSlice {sa sb : Signedness} {w m : Nat}
    (len : Nat) (a : VVal sa w) (base : VVal sb m) : VVal .unsigned len :=
  match sb with
  | .unsigned => ⟨a.vec.extractMinusSlice len base.vec⟩
  | .signed   => ⟨a.vec.extractMinusSliceSigned len base.vec⟩

/-- 静态局部切片覆写 `old[start + len - 1 : start] = rhs`（保持目标变量原有符号性 `s`）。 -/
@[simp] def updateSlice {s sr : Signedness} {w : Nat}
    (start len : Nat) (old : VVal s w) (rhs : VVal sr len) : VVal s w :=
  ⟨old.vec.updateSlice start len rhs.vec⟩

/-- 动态 `+:` 局部切片覆写 `old[base +: len] = rhs`（支持有符号负索引安全越界裁切）。 -/
@[simp] def updatePlusSlice {s sb sr : Signedness} {w m : Nat}
    (len : Nat) (old : VVal s w) (base : VVal sb m) (rhs : VVal sr len) : VVal s w :=
  match sb with
  | .unsigned => ⟨FourVec.updatePlusSlice len old.vec base.vec rhs.vec⟩
  | .signed   => ⟨FourVec.updatePlusSliceSigned len old.vec base.vec rhs.vec⟩

/-- 动态 `-:` 局部切片覆写 `old[base -: len] = rhs`（支持有符号负索引安全越界忽略）。 -/
@[simp] def updateMinusSlice {s sb sr : Signedness} {w m : Nat}
    (len : Nat) (old : VVal s w) (base : VVal sb m) (rhs : VVal sr len) : VVal s w :=
  match sb with
  | .unsigned => ⟨FourVec.updateMinusSlice len old.vec base.vec rhs.vec⟩
  | .signed   => ⟨FourVec.updateMinusSliceSigned len old.vec base.vec rhs.vec⟩

/-- 动态索引单比特覆写 `old[idx] = bitVal`（当 `idx` 越界时保持原值，含 `'bx` 时整条污染为 `'bx`）。 -/
@[simp] def updateDynBit {s si sr : Signedness} {w m : Nat}
    (old : VVal s w) (idx : VVal si m) (rhs : VVal sr 1) : VVal s w :=
  updatePlusSlice 1 old idx rhs

/-- 一元归约与逻辑算子（结果均为 1-bit `.unsigned`）。 -/
@[simp] def redAnd  {s : Signedness} {w : Nat} (a : VVal s w) : VVal .unsigned 1 := ⟨a.vec.redAnd⟩
@[simp] def redNand {s : Signedness} {w : Nat} (a : VVal s w) : VVal .unsigned 1 := ⟨a.vec.redNand⟩
@[simp] def redOr   {s : Signedness} {w : Nat} (a : VVal s w) : VVal .unsigned 1 := ⟨a.vec.redOr⟩
@[simp] def redNor  {s : Signedness} {w : Nat} (a : VVal s w) : VVal .unsigned 1 := ⟨a.vec.redNor⟩
@[simp] def redXor  {s : Signedness} {w : Nat} (a : VVal s w) : VVal .unsigned 1 := ⟨a.vec.redXor⟩
@[simp] def redXnor {s : Signedness} {w : Nat} (a : VVal s w) : VVal .unsigned 1 := ⟨a.vec.redXnor⟩
@[simp] def lnot    {s : Signedness} {w : Nat} (a : VVal s w) : VVal .unsigned 1 := ⟨a.vec.lnot⟩
@[simp] def land    {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  ⟨a.vec.land b.vec⟩
@[simp] def lor     {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  ⟨a.vec.lor b.vec⟩

/-- 逻辑相等 `a == b`（自动按 `maxW w₁ w₂` 与 `combineSign s₁ s₂` 对齐后比较，返回 1-bit `.unsigned`）。 -/
@[simp] def eq {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  let cs := combineSign s₁ s₂
  let cw := FourVec.maxW w₁ w₂
  ⟨(a.resizeInCtx cs cw).vec.veq (b.resizeInCtx cs cw).vec⟩

/-- 逻辑不等 `a != b`。 -/
@[simp] def ne {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  ⟨(eq a b).vec.bnot⟩

/-- 四态字面全等 `a === b`。 -/
@[simp] def caseEq {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  let cs := combineSign s₁ s₂
  let cw := FourVec.maxW w₁ w₂
  ⟨(a.resizeInCtx cs cw).vec.caseEq (b.resizeInCtx cs cw).vec⟩

/-- 四态字面不全等 `a !== b`。 -/
@[simp] def caseNe {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  ⟨(caseEq a b).vec.bnot⟩

/-- 大小比较 `a < b`（自动根据 `combineSign s₁ s₂` 选择有符号 `slt` 或无符号 `ult`！）。 -/
@[simp] def lt {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  -- 按 IEEE 1364-2005 第 5.5.1 节：比较运算符的两个操作数共同构成一个自封闭上下文（位宽取 `max(w₁, w₂)`，符号遵循无符号传染）
  let cs := combineSign s₁ s₂
  let cw := FourVec.maxW w₁ w₂
  -- 先按共同上下文符号 `cs` 将较窄一侧做符号扩展（当双方均 `signed`）或零扩展（任一方 `unsigned`），再执行同宽四态比较
  let a' := (a.resizeInCtx cs cw).vec
  let b' := (b.resizeInCtx cs cw).vec
  match cs with
  | .unsigned => ⟨a'.ult b'⟩
  | .signed   => ⟨a'.slt b'⟩

/-- 大小比较 `a <= b`。 -/
@[simp] def le {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  let cs := combineSign s₁ s₂
  let cw := FourVec.maxW w₁ w₂
  let a' := (a.resizeInCtx cs cw).vec
  let b' := (b.resizeInCtx cs cw).vec
  match cs with
  | .unsigned => ⟨a'.ule b'⟩
  | .signed   => ⟨a'.sle b'⟩

/-- 大小比较 `a > b`。 -/
@[simp] def gt {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  lt b a

/-- 大小比较 `a >= b`。 -/
@[simp] def ge {s₁ s₂ : Signedness} {w₁ w₂ : Nat} (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal .unsigned 1 :=
  le b a

/-- 同类型四态三目选择 `cond ? t : f`。 -/
@[simp] def mux {sc s : Signedness} {wc w : Nat}
    (cond : VVal sc wc) (t f : VVal s w) : VVal s w :=
  ⟨FourVec.mux cond.vec t.vec f.vec⟩

end VVal

/-! ### 5. 保留 Verilog-2005 原名的辅助数据类型与编译期常量系统函数 -/

/-- Verilog `integer` 类型（IEEE 1364-2005 第 3.9 节：32 位有符号四态寄存器变量类型，常用于过程块循环与累加）。 -/
abbrev integer : Type := VVal .signed 32

/-- Verilog `genvar` 类型（IEEE 1364-2005 第 12.4.1 节：Elaboration 生成块编译期整数索引变量）。 -/
abbrev genvar : Type := Int

/-- Verilog `parameter` 模块参数类型标记（默认承载 `Nat` 位宽/深度参数，亦可指定 `parameter String` 或 `parameter (VVal .unsigned 1)`）。 -/
abbrev parameter (α : Type := Nat) : Type := α

/-- Verilog `localparam` 局部派生参数类型标记。 -/
abbrev localparam (α : Type := Nat) : Type := α

/-- Verilog-2005 系统常量函数 `$clog2(n)`（IEEE 1364-2005 第 17.11.1 节：返回 $\lceil \log_2(n) \rceil$，且 `clog2 0 = 0`, `clog2 1 = 0`）。 -/
@[simp] def clog2 (n : Nat) : Nat :=
  -- 对 `n ≥ 2`，利用恒等式 `⌈log₂ n⌉ = ⌊log₂ (n - 1)⌋ + 1`（例如 `n=4 ↦ log₂(3)+1 = 2`, `n=5 ↦ log₂(4)+1 = 3`）
  if n ≤ 1 then 0 else Nat.log2 (n - 1) + 1

/-- 系统函数 `$signed(x)` 顶层便捷别名。 -/
@[simp] def vsigned {s : Signedness} {w : Nat} (x : VVal s w) : VVal .signed w := x.toSigned

/-- 系统函数 `$unsigned(x)` 顶层便捷别名。 -/
@[simp] def vunsigned {s : Signedness} {w : Nat} (x : VVal s w) : VVal .unsigned w := x.toUnsigned

end Verilog05
