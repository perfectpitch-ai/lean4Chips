/-
  Verilog05.Signal
  第 2 阶段：离散时钟周期信号流 `Signal α := Nat → α` 及保留 Verilog-2005 原名的核心信号类型：
  - `wire`、`uwire`、`tri`（线网信号，默认 1-bit 无符号）
  - `reg`（过程赋值信号，可由组合 `always @*` 或时序 `always @(posedge clk)` 驱动，默认 1-bit 无符号）
  同时将基础算术、按位、拼接与比较算子逐周期（零周期延迟）提升至信号层，并提供测试激励与波形表采样工具。
-/
import Verilog05.Basic

namespace Verilog05

/-- 离散时钟周期同步信号流：`t : Nat` 代表第 `t` 个时钟采样周期，`sig t` 为该周期上的瞬时数据。 -/
abbrev Signal (α : Type) : Type := Nat → α

/-! ### 1. 保留 Verilog-2005 原名的核心信号类型定义 -/

/-- Verilog `wire` 线网信号类型：
    - `wire`：默认 `1`-bit 无符号线网（对照 `wire a;`）；
    - `wire 8`：`8`-bit 无符号线网（对照 `wire [7:0] a;`）；
    - `wire 8 .signed`：`8`-bit 有符号线网（对照 `wire signed [7:0] a;`）。 -/
abbrev wire (w : Nat := 1) (s : Signedness := .unsigned) : Type :=
  Signal (VVal s w)

/-- Verilog-2005 `uwire` 单驱动无决议线网信号类型。 -/
abbrev uwire (w : Nat := 1) (s : Signedness := .unsigned) : Type :=
  Signal (VVal s w)

/-- Verilog `tri` 三态总线线网信号类型。 -/
abbrev tri (w : Nat := 1) (s : Signedness := .unsigned) : Type :=
  Signal (VVal s w)

/-- Verilog `reg` 变量信号类型：
    - `reg`：默认 `1`-bit 无符号变量（对照 `reg q;`）；
    - `reg 8`：`8`-bit 无符号变量（对照 `reg [7:0] q;`）；
    - `reg 8 .signed`：`8`-bit 有符号变量（对照 `reg signed [7:0] q;`）。 -/
abbrev reg (w : Nat := 1) (s : Signedness := .unsigned) : Type :=
  Signal (VVal s w)

/-- 跨周期持续存在的模块级 `integer` 寄存器信号别名（等价于 `reg 32 .signed`）。 -/
abbrev integer_reg : Type := reg 32 .signed

/-! ### 2. 信号层逐点（Pointwise，不改周期）运算符实例提升 -/

namespace Signal

/-- 恒定信号（在所有周期输出同一常量 `v`）。 -/
@[simp] def const {α : Type} (v : α) : Signal α := fun _ => v

/-- 单信号逐周期映射。 -/
@[simp] def map {α β : Type} (f : α → β) (s : Signal α) : Signal β :=
  fun t => f (s t)

/-- 双信号逐周期合并。 -/
@[simp] def map2 {α β γ : Type} (f : α → β → γ) (s₁ : Signal α) (s₂ : Signal β) : Signal γ :=
  fun t => f (s₁ t) (s₂ t)

end Signal

instance {α : Type} {n : Nat} [OfNat α n] : OfNat (Signal α) n where
  ofNat := fun _ => OfNat.ofNat n

instance {α : Type} [Inhabited α] : Inhabited (Signal α) where
  default := fun _ => default

instance {α : Type} [Complement α] : Complement (Signal α) where
  complement a := fun t => ~~~(a t)

instance {α : Type} [AndOp α] : AndOp (Signal α) where
  and a b := fun t => (a t) &&& (b t)

instance {α : Type} [OrOp α] : OrOp (Signal α) where
  or a b := fun t => (a t) ||| (b t)

instance {α : Type} [XorOp α] : XorOp (Signal α) where
  xor a b := fun t => (a t) ^^^ (b t)

instance {α : Type} [Neg α] : Neg (Signal α) where
  neg a := fun t => -(a t)

instance {α : Type} [Add α] : Add (Signal α) where
  add a b := fun t => (a t) + (b t)

instance {α : Type} [Sub α] : Sub (Signal α) where
  sub a b := fun t => (a t) - (b t)

instance {α : Type} [Mul α] : Mul (Signal α) where
  mul a b := fun t => (a t) * (b t)

instance {α : Type} [Div α] : Div (Signal α) where
  div a b := fun t => (a t) / (b t)

instance {α : Type} [Mod α] : Mod (Signal α) where
  mod a b := fun t => (a t) % (b t)

instance {α β γ : Type} [HAppend α β γ] : HAppend (Signal α) (Signal β) (Signal γ) where
  hAppend a b := fun t => (a t) ++ (b t)

@[simp] theorem Signal.ofNat_apply {α : Type} {n : Nat} [OfNat α n] (t : Nat) :
    (no_index (OfNat.ofNat n) : Signal α) t = (OfNat.ofNat n : α) := rfl

@[simp] theorem Signal.bnot_apply {α : Type} [Complement α] (a : Signal α) (t : Nat) :
    (~~~a) t = ~~~(a t) := rfl

@[simp] theorem Signal.band_apply {α : Type} [AndOp α] (a b : Signal α) (t : Nat) :
    (a &&& b) t = (a t &&& b t) := rfl

@[simp] theorem Signal.bor_apply {α : Type} [OrOp α] (a b : Signal α) (t : Nat) :
    (a ||| b) t = (a t ||| b t) := rfl

@[simp] theorem Signal.bxor_apply {α : Type} [XorOp α] (a b : Signal α) (t : Nat) :
    (a ^^^ b) t = (a t ^^^ b t) := rfl

@[simp] theorem Signal.neg_apply {α : Type} [Neg α] (a : Signal α) (t : Nat) :
    (-a) t = -(a t) := rfl

@[simp] theorem Signal.add_apply {α : Type} [Add α] (a b : Signal α) (t : Nat) :
    (a + b) t = (a t + b t) := rfl

@[simp] theorem Signal.sub_apply {α : Type} [Sub α] (a b : Signal α) (t : Nat) :
    (a - b) t = (a t - b t) := rfl

@[simp] theorem Signal.mul_apply {α : Type} [Mul α] (a b : Signal α) (t : Nat) :
    (a * b) t = (a t * b t) := rfl

@[simp] theorem Signal.div_apply {α : Type} [Div α] (a b : Signal α) (t : Nat) :
    (a / b) t = (a t / b t) := rfl

@[simp] theorem Signal.mod_apply {α : Type} [Mod α] (a b : Signal α) (t : Nat) :
    (a % b) t = (a t % b t) := rfl

@[simp] theorem Signal.append_apply {α β γ : Type} [HAppend α β γ]
    (a : Signal α) (b : Signal β) (t : Nat) :
    (a ++ b) t = (a t ++ b t) := rfl

/-! ### 3. 信号级常用切片、比较、逻辑与多路选择提升函数（零周期延迟） -/

namespace Signal

-- 信号级静态/动态位选择与区间切片提升
@[simp] def slice {s : Signedness} {w : Nat} (start len : Nat) (sig : Signal (VVal s w)) : wire len :=
  fun t => (sig t).slice start len

@[simp] def bitConst {s : Signedness} {w : Nat} (k : Nat) (sig : Signal (VVal s w)) : wire 1 :=
  fun t => (sig t).bitConst k

@[simp] def bit {sa si : Signedness} {w m : Nat}
    (sig : Signal (VVal sa w)) (idx : Signal (VVal si m)) : wire 1 :=
  fun t => (sig t).bit (idx t)

@[simp] def plusSlice {sa sb : Signedness} {w m : Nat}
    (len : Nat) (sig : Signal (VVal sa w)) (base : Signal (VVal sb m)) : wire len :=
  fun t => (sig t).plusSlice len (base t)

@[simp] def minusSlice {sa sb : Signedness} {w m : Nat}
    (len : Nat) (sig : Signal (VVal sa w)) (base : Signal (VVal sb m)) : wire len :=
  fun t => (sig t).minusSlice len (base t)

-- 信号级相等与有符号/无符号关系比较提升（输出 1-bit 无符号 `wire 1`）
@[simp] def eq {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : Signal (VVal s₁ w₁)) (b : Signal (VVal s₂ w₂)) : wire 1 :=
  fun t => VVal.eq (a t) (b t)

@[simp] def ne {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : Signal (VVal s₁ w₁)) (b : Signal (VVal s₂ w₂)) : wire 1 :=
  fun t => VVal.ne (a t) (b t)

@[simp] def lt {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : Signal (VVal s₁ w₁)) (b : Signal (VVal s₂ w₂)) : wire 1 :=
  fun t => VVal.lt (a t) (b t)

@[simp] def le {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : Signal (VVal s₁ w₁)) (b : Signal (VVal s₂ w₂)) : wire 1 :=
  fun t => VVal.le (a t) (b t)

@[simp] def gt {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : Signal (VVal s₁ w₁)) (b : Signal (VVal s₂ w₂)) : wire 1 :=
  fun t => VVal.gt (a t) (b t)

@[simp] def ge {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : Signal (VVal s₁ w₁)) (b : Signal (VVal s₂ w₂)) : wire 1 :=
  fun t => VVal.ge (a t) (b t)

-- 信号级逻辑与/或/非及四态多路选择提升
@[simp] def land {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : Signal (VVal s₁ w₁)) (b : Signal (VVal s₂ w₂)) : wire 1 :=
  fun t => VVal.land (a t) (b t)

@[simp] def lor {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (a : Signal (VVal s₁ w₁)) (b : Signal (VVal s₂ w₂)) : wire 1 :=
  fun t => VVal.lor (a t) (b t)

@[simp] def lnot {s : Signedness} {w : Nat} (a : Signal (VVal s w)) : wire 1 :=
  fun t => VVal.lnot (a t)

@[simp] def mux {sc s : Signedness} {wc w : Nat}
    (cond : Signal (VVal sc wc)) (tSig fSig : Signal (VVal s w)) : wire w s :=
  fun t => VVal.mux (cond t) (tSig t) (fSig t)

/-! ### 4. 测试激励构造与多周期波形表采样工具 -/

/-- 由有限列表构造测试激励信号：前 `xs.length` 拍依次取列表元素，超出后保持 `fallback`。 -/
def ofList {α : Type} (fallback : α) (xs : List α) : Signal α :=
  fun t => xs[t]?.getD fallback

/-- 采样信号在前 `cycles` 个时钟周期 `[0 .. cycles - 1]` 上的取值列表。 -/
def sample {α : Type} (cycles : Nat) (sig : Signal α) : List α :=
  (List.range cycles).map sig

/-- 采样并渲染多路命名信号的对齐波形文本表（供 `#eval` 与 `iverilog` 逐拍对拍核验使用）。 -/
def renderWaveTable (cycles : Nat) (probes : List (String × (Nat → String))) : String :=
  -- 组装表头行 `cycle | sig1 | sig2 ...`
  let header := "cycle" :: probes.map Prod.fst
  let headerLine := String.intercalate " | " header
  -- 逐拍 `[0 .. cycles - 1]` 采样各探针字符串并按竖线分隔拼接为多行表格
  let rows := (List.range cycles).map fun t =>
    let cells := (toString t) :: probes.map (fun (_, fn) => fn t)
    String.intercalate " | " cells
  String.intercalate "\n" (headerLine :: rows)

/-- 便捷构造波形表探针列 `(列名, 信号)`。 -/
def probe {α : Type} [ToString α] (name : String) (sig : Signal α) : String × (Nat → String) :=
  (name, fun t => toString (sig t))

end Signal

end Verilog05
