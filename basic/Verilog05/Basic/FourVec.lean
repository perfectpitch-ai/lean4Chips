/-
  Verilog05.Basic.FourVec
  基于双原生 `BitVec w` 位平面构建的多比特四态硬件向量 `FourVec w`，
  包含四态字面量构造、位宽扩展/拼接/静态切片、按位逻辑运算及与 1-bit `Logic4` 的逐位同构证明。
-/
import Std.Tactic.BVDecide
import Verilog05.Basic.Logic4

namespace Verilog05

/-- `w` 比特四态 Verilog 位向量，采用双 `BitVec w` 位平面 `(val, xz)` 无冗余双射编码：
    - 当 `xz[i] = 0` 时：该位为确定二值态，具体取值为 `val[i]`（`0` 或 `1`）；
    - 当 `xz[i] = 1` 时：该位为非二值态（其中 `val[i] = 0` 表示未知态 `x`，`val[i] = 1` 表示高阻态 `z`）。 -/
@[ext]
structure FourVec (w : Nat) : Type where
  val : BitVec w
  xz  : BitVec w
  deriving DecidableEq, Repr, Inhabited

namespace FourVec

/-- 将纯二值 `BitVec w` 零开销提升为 `FourVec w`（`xz` 掩码全为 `0`）。 -/
@[simp] def ofBV {w : Nat} (v : BitVec w) : FourVec w :=
  { val := v, xz := 0#w }

/-- 将 1-bit `Logic4` 单值提升为 `FourVec 1`。 -/
@[simp] def ofLogic4 (b : Logic4) : FourVec 1 :=
  let p := b.toPair
  { val := BitVec.ofBool p.1, xz := BitVec.ofBool p.2 }

/-- 构造宽度为 `w` 的全 `0` 确定态向量。 -/
@[simp] def zero (w : Nat) : FourVec w :=
  { val := 0#w, xz := 0#w }

/-- 构造宽度为 `w` 的全 `1` 确定态向量（如 `{w{1'b1}}`）。 -/
@[simp] def allOnes (w : Nat) : FourVec w :=
  { val := BitVec.allOnes w, xz := 0#w }

/-- 构造宽度为 `w` 的全未知态向量（对应 `'bx`）。 -/
@[simp] def allX (w : Nat) : FourVec w :=
  { val := 0#w, xz := BitVec.allOnes w }

/-- 构造宽度为 `w` 的全高阻态向量（对应 `'bz`）。 -/
@[simp] def allZ (w : Nat) : FourVec w :=
  { val := BitVec.allOnes w, xz := BitVec.allOnes w }

/-- 支持直接书写自然数字面量（如 `(25 : FourVec 8)`），按模 `2^w` 的确定二值常量解释。 -/
instance {w n : Nat} : OfNat (FourVec w) n where
  ofNat := ofBV (BitVec.ofNat w n)

/-- 按 IEEE 1364-2005 第 3.5.1 节解析二进制四态字符串（如 `"10x0"`、`"1???"`、`"_xz"`）：
    - 支持字符 `'0'`、`'1'`、`'x'`/`'X'`、`'z'`/`'Z'`、`'?'`（等价于 `'z'`），自动忽略下划线 `'_'`（其余非标准字符保守按 `'x'` 处理）；
    - 若位数不足 `w`：按标准规则，最左侧显式位为 `x` 则高位补 `x`，为 `z`/`?` 则高位补 `z`，否则高位补 `0`；
    - 若位数超过 `w`：保留低 `w` 位。 -/
def ofBinStr (w : Nat) (s : String) : FourVec w :=
  -- 第 1 步：单字符解析器。
  -- 按 IEEE 1364-2005 第 3.5.1 节，'?' 在二进制字面量中等价于高阻/通配态 'z'；
  -- 下划线 '_' 仅作视觉分隔符，返回 `none` 以便在 `filterMap` 中直接剔除。
  let parseChar (c : Char) : Option Logic4 :=
    match c with
    | '0'       => some .v0
    | '1'       => some .v1
    | 'x' | 'X' => some .vx
    | 'z' | 'Z' | '?' => some .vz
    | '_'       => none
    | _         => some .vx
  -- 提取剔除 '_' 后的显式四态位序列（保持字符串原始左高右低 MSB-first 顺序）
  let parsed : List Logic4 := s.toList.filterMap parseChar
  -- 第 2 步：确定左侧不足位宽时的填充位（IEEE 1364-2005 第 3.5.1 节特殊左扩展规则）：
  -- 注意无符号二进制字面量**不会**把最高位 '1' 符号扩展为 '1'（"10" 扩至 4 位应为 "0010"）；
  -- 但若最左侧显式位为 'x' 或 'z'，标准要求高位必须相应补 'x' 或 'z'（如 4'bx0 == 4'bxxx0）！
  let padBit : Logic4 :=
    match parsed.head? with
    | some .vx => .vx
    | some .vz => .vz
    | _        => .v0
  -- 第 3 步：对齐到目标位宽 `w`。
  -- 若显式位数少于 `w`，在左侧（高位）前置 `w - parsed.length` 个 `padBit`；
  -- 若显式位数多于 `w`，丢弃左侧溢出的高位，仅保留最右侧低 `w` 位。
  let padded : List Logic4 :=
    if parsed.length < w then
      List.replicate (w - parsed.length) padBit ++ parsed
    else
      parsed.drop (parsed.length - w)
  -- 第 4 步：反转为低位在前（LSB = 索引 0），以便与 `BitVec` 的第 `i` 位（`1#w <<< i`）一一对应。
  let lsbFirst := padded.reverse
  -- 第 5 步：位平面组装器。
  -- 给定单比特投影函数 `proj`（取 `toPair.1` 生成 `val` 平面，取 `toPair.2` 生成 `xz` 平面），
  -- 遍历 `i ∈ [0, w)`，若第 `i` 位投影为 `true`，则用按位或置起 `BitVec` 的第 `i` 位。
  let mkPlane (proj : Logic4 → Bool) : BitVec w :=
    (List.range w).foldl (fun acc i =>
      let b := match lsbFirst[i]? with | some x => proj x | none => false
      if b then acc ||| (1#w <<< i) else acc) 0#w
  { val := mkPlane (fun x => (x.toPair).1),
    xz  := mkPlane (fun x => (x.toPair).2) }

/-- 判断整条向量是否完全不含 `x` 或 `z` 位。 -/
@[simp] def isTwoState {w : Nat} (a : FourVec w) : Bool :=
  a.xz == 0#w

/-- 提取第 `i` 位（LSB = 0）对应的 1-bit `Logic4` 值（越界 `i ≥ w` 时按 `0` 返回）。 -/
@[simp] def getBit {w : Nat} (a : FourVec w) (i : Nat) : Logic4 :=
  Logic4.ofPair (a.val.getLsbD i, a.xz.getLsbD i)

/-- 格式化为标准 Verilog 二进制字面量字符串（例如 `"8'b000110xz"`）。 -/
def toVerilogBin {w : Nat} (a : FourVec w) : String :=
  -- `List.range w` 产生 `[0, 1, ..., w-1]`（LSB 到 MSB），反转后按 Verilog 习惯从最高位打印到最低位
  let bits := (List.range w).reverse.map fun i => (a.getBit i).toChar
  s!"{w}'b{String.ofList bits}"

instance {w : Nat} : ToString (FourVec w) where
  toString := toVerilogBin

/-- 提取所有确定为 `1`（`val=1, xz=0`）的位掩码。 -/
@[simp] def isOneMask {w : Nat} (a : FourVec w) : BitVec w :=
  a.val &&& (~~~a.xz)

/-- 提取所有确定为 `0`（`val=0, xz=0`）的位掩码。 -/
@[simp] def isZeroMask {w : Nat} (a : FourVec w) : BitVec w :=
  (~~~a.val) &&& (~~~a.xz)

/-- 提取所有为高阻 `z`（`val=1, xz=1`）的位掩码（用于 `casez` 通配符识别与三态决议）。 -/
@[simp] def isZMask {w : Nat} (a : FourVec w) : BitVec w :=
  a.val &&& a.xz

/-- 提取所有为未知 `x`（`val=0, xz=1`）的位掩码。 -/
@[simp] def isXMask {w : Nat} (a : FourVec w) : BitVec w :=
  (~~~a.val) &&& a.xz

/-- 将向量中的高阻 `z` 位统一归一化为未知 `x` 位（供逻辑门和移位输入预处理使用）。 -/
@[simp] def zToX {w : Nat} (a : FourVec w) : FourVec w :=
  -- 在 `(val, xz)` 编码中，`z = (1, 1)` 而 `x = (0, 1)`：
  -- 用 `~~~a.xz` 掩蔽 `val` 后，凡 `xz = 1` 的位其 `val` 均被清零（`z` 变为 `x`，`x` 仍为 `x`），
  -- 而 `xz = 0` 的二值位满足 `~~~0 = 1`，故 `0` 与 `1` 原样保留。
  { val := a.val &&& (~~~a.xz), xz := a.xz }

/-! ### 位宽缩放、重复与结构切片操作 -/

/-- 零扩展（当 `v < w` 时为截断高位）至目标宽度 `v`，扩展出的高位填充确定 `0`。 -/
@[simp] def zeroExtend {w : Nat} (v : Nat) (a : FourVec w) : FourVec v :=
  { val := a.val.zeroExtend v, xz := a.xz.zeroExtend v }

/-- 高位截断别名（保留低 `v` 位；若 `v > w` 则零扩展）。 -/
@[simp] def truncate {w : Nat} (v : Nat) (a : FourVec w) : FourVec v :=
  zeroExtend v a

/-- 四态符号扩展（当 `v < w` 时为截断高位）至目标宽度 `v`：
    按 IEEE 1364-2005 表 4-1 完整复制原最高位 MSB 的四态值（`0`、`1`、`x` 或 `z`）。 -/
@[simp] def signExtend {w : Nat} (v : Nat) (a : FourVec w) : FourVec v :=
  { val := a.val.signExtend v, xz := a.xz.signExtend v }

/-- 位宽等式转换（供参数化模块依赖位宽对齐使用）。 -/
@[simp] def cast {w₁ w₂ : Nat} (h : w₁ = w₂) (a : FourVec w₁) : FourVec w₂ :=
  { val := a.val.cast h, xz := a.xz.cast h }

/-- 位拼接 `{msb, lsb}`（中缀记号 `msb ++ lsb`，左操作数位于高位 MSB 侧）。 -/
@[simp] def append {n m : Nat} (msb : FourVec n) (lsb : FourVec m) : FourVec (n + m) :=
  { val := msb.val ++ lsb.val, xz := msb.xz ++ lsb.xz }

instance {n m : Nat} : HAppend (FourVec n) (FourVec m) (FourVec (n + m)) where
  hAppend := append

/-- 位重复 `{k{a}}`，将 `w` 位向量重复拼接 `k` 次，总位宽为 `w * k`。 -/
@[simp] def replicate {w : Nat} (k : Nat) (a : FourVec w) : FourVec (w * k) :=
  { val := a.val.replicate k, xz := a.xz.replicate k }

/-- 静态常量部分选择 `a[start + len - 1 : start]`（已归一化至 LSB = 0 索引坐标）。 -/
@[simp] def extractSlice {w : Nat} (start len : Nat) (a : FourVec w) : FourVec len :=
  { val := a.val.extractLsb' start len, xz := a.xz.extractLsb' start len }

/-! ### 多比特按位逻辑运算、三态决议及与 1-bit `Logic4` 的逐位同构证明 -/

/-- 多比特四态按位非（`~a`）：
    - 二值位（`xz = 0`）：`val` 取反（`0 ↔ 1`），`xz` 保持 `0`；
    - 非二值位（`xz = 1`，含 `x` 与 `z`）：`~~~a.xz = 0` 将 `val` 强制置 `0` 且保持 `xz = 1`，即统一输出 `'x'` `(0, 1)`。 -/
@[simp] def bnot {w : Nat} (a : FourVec w) : FourVec w :=
  { val := (~~~a.val) &&& (~~~a.xz), xz := a.xz }

/-- 多比特四态按位与（`a & b`）：
    - `out1`：仅当两侧同时为确定 `1` `(1, 0)` 时结果才为确定 `1`；
    - `out0`：任一侧为确定 `0` `(0, 0)` 即吸收另一侧的 `x`/`z`，结果确定为 `0`；
    - 其余位（既非确定 `0` 亦非确定 `1`）必为未知态 `'x'` `(val = 0, xz = 1)`：
      由于 `out1` 与 `out0` 互斥，直接取 `val := out1`、`xz := ~~~(out0 ||| out1)` 即精确编码四态结果。 -/
@[simp] def band {w : Nat} (a b : FourVec w) : FourVec w :=
  let out1 := a.isOneMask &&& b.isOneMask
  let out0 := a.isZeroMask ||| b.isZeroMask
  { val := out1, xz := ~~~(out0 ||| out1) }

/-- 多比特四态按位或（`a | b`）：
    - `out1`：任一侧为确定 `1` 即吸收另一侧的 `x`/`z`，结果确定为 `1`；
    - `out0`：仅当两侧同时为确定 `0` 时结果才为确定 `0`；
    - 其余不确定位由 `val := out1`、`xz := ~~~(out0 ||| out1)` 编码为 `'x'` `(0, 1)`。 -/
@[simp] def bor {w : Nat} (a b : FourVec w) : FourVec w :=
  let out1 := a.isOneMask ||| b.isOneMask
  let out0 := a.isZeroMask &&& b.isZeroMask
  { val := out1, xz := ~~~(out0 ||| out1) }

/-- 多比特四态按位异或（`a ^ b`）：
    - 异或无控制吸收值：只要任一侧该位含 `x` 或 `z`（`xz := a.xz ||| b.xz` 为 `1`），结果即为 `'x'` `(0, 1)`；
    - 两侧均为二值位（`xz = 0`）时，取标准二值异或 `a.val ^^^ b.val`，并用 `~~~xz` 确保未知位上的 `val` 严格归零为 `'x'`（而非 `'z'`）。 -/
@[simp] def bxor {w : Nat} (a b : FourVec w) : FourVec w :=
  let xz := a.xz ||| b.xz
  { val := (a.val ^^^ b.val) &&& (~~~xz), xz := xz }

@[simp] def bxnor {w : Nat} (a b : FourVec w) : FourVec w :=
  bnot (bxor a b)

/-- 多比特三态 `wire`/`tri` 线网逐位决议函数（精确对应 1-bit `Logic4.wireResolve`）：
    - 若两驱动均为 `z` $\implies$ `z` `(val=1, xz=1)`；
    - 若一方为 `z` 另一方非 `z` $\implies$ 取非 `z` 方；
    - 若双方同为确定 `0` 得 `0`，同为确定 `1` 得 `1`；
    - 其余（`0` 与 `1` 冲突或含 `x`）$\implies$ `x` `(val=0, xz=1)`。 -/
@[simp] def wireResolve {w : Nat} (a b : FourVec w) : FourVec w :=
  -- 提取两侧处于高阻浮空 `z` `(1, 1)` 的位掩码
  let az   := a.isZMask
  let bz   := b.isZMask
  -- 情形 1（结果为 `z`）：仅当两侧均浮空不驱动
  let outZ := az &&& bz
  -- 情形 2（结果为确定 `1`）：两侧均为 `1`，或一侧为 `1` 而另一侧浮空 `z`
  let out1 := (a.isOneMask &&& (b.isOneMask ||| bz)) ||| (b.isOneMask &&& az)
  -- 情形 3（结果为确定 `0`）：两侧均为 `0`，或一侧为 `0` 而另一侧浮空 `z`
  let out0 := (a.isZeroMask &&& (b.isZeroMask ||| bz)) ||| (b.isZeroMask &&& az)
  -- 情形 4（结果为冲突/未知 `x`）：所有不属于 `{z, 1, 0}` 的剩余位（如 `0` 与 `1` 短接冲突，或任一有效驱动本身为 `x`）
  let outX := ~~~(outZ ||| out1 ||| out0)
  -- 按双平面编码合成：`val = 1` 当且仅当结果为 `1` `(1,0)` 或 `z` `(1,1)`；`xz = 1` 当且仅当结果为 `z` `(1,1)` 或 `x` `(0,1)`
  { val := out1 ||| outZ,
    xz  := outZ ||| outX }

instance {w : Nat} : Complement (FourVec w) := ⟨bnot⟩
instance {w : Nat} : AndOp (FourVec w)      := ⟨band⟩
instance {w : Nat} : OrOp (FourVec w)       := ⟨bor⟩
instance {w : Nat} : XorOp (FourVec w)      := ⟨bxor⟩

@[simp] theorem ofNat_val {w n : Nat} : (no_index (OfNat.ofNat n) : FourVec w).val = BitVec.ofNat w n := rfl
@[simp] theorem ofNat_xz  {w n : Nat} : (no_index (OfNat.ofNat n) : FourVec w).xz  = 0#w := rfl
@[simp] theorem bnot_eq   {w : Nat} (a : FourVec w) : ~~~a = bnot a := rfl
@[simp] theorem band_eq   {w : Nat} (a b : FourVec w) : a &&& b = band a b := rfl
@[simp] theorem bor_eq    {w : Nat} (a b : FourVec w) : a ||| b = bor a b := rfl
@[simp] theorem bxor_eq   {w : Nat} (a b : FourVec w) : a ^^^ b = bxor a b := rfl
-- 注：此处用 `no_index (n + m)` 避免 Lean `simp` 判别树因目标位宽已化简为具体常数（如 `12` vs `3 + 9`）而漏配 `++`
@[simp] theorem append_eq {n m : Nat} (a : FourVec n) (b : FourVec m) :
    @HAppend.hAppend (FourVec n) (FourVec m) (FourVec (no_index (n + m))) inferInstance a b = append a b := rfl

/-- 证明多比特按位非在任意有效位 `i < w` 上严格等价于 1-bit `Logic4.bnot`。 -/
theorem getBit_bnot {w : Nat} (a : FourVec w) (i : Nat) (hi : i < w) :
    (~~~a).getBit i = ~~~(a.getBit i) := by
  -- 将类型类记号 `~~~` 显式对齐为底层函数 `FourVec.bnot` 与 `Logic4.bnot`
  change (bnot a).getBit i = Logic4.bnot (a.getBit i)
  -- 利用 `BitVec.getLsbD_and/not` 与边界条件 `hi : i < w`，将向量级位运算下推为第 `i` 位的 `Bool` 运算
  simp only [getBit, bnot, BitVec.getLsbD_and, BitVec.getLsbD_not, hi, decide_true, Bool.true_and]
  -- 对第 `i` 位双平面 `(val[i], xz[i])` 的 `2 × 2 = 4` 种布尔取值穷举核验真值表
  cases a.val.getLsbD i <;> cases a.xz.getLsbD i <;> rfl

/-- 证明多比特按位与在任意有效位 `i < w` 上严格等价于 1-bit `Logic4.band`。 -/
theorem getBit_band {w : Nat} (a b : FourVec w) (i : Nat) (hi : i < w) :
    (a &&& b).getBit i = (a.getBit i &&& b.getBit i) := by
  change (band a b).getBit i = Logic4.band (a.getBit i) (b.getBit i)
  -- 将 `band` 内部的 `isOneMask`/`isZeroMask` 按位与、或、非全部下推至第 `i` 位布尔表达式
  simp only [getBit, band, isOneMask, isZeroMask,
             BitVec.getLsbD_and, BitVec.getLsbD_or, BitVec.getLsbD_not, hi, decide_true, Bool.true_and]
  -- 穷举双操作数第 `i` 位的 `4 × 4 = 16` 种四态组合，逐项与 `Logic4.band` 真值表完全一致
  cases a.val.getLsbD i <;> cases a.xz.getLsbD i <;>
  cases b.val.getLsbD i <;> cases b.xz.getLsbD i <;> rfl

/-- 证明多比特按位或在任意有效位 `i < w` 上严格等价于 1-bit `Logic4.bor`。 -/
theorem getBit_bor {w : Nat} (a b : FourVec w) (i : Nat) (hi : i < w) :
    (a ||| b).getBit i = (a.getBit i ||| b.getBit i) := by
  change (bor a b).getBit i = Logic4.bor (a.getBit i) (b.getBit i)
  simp only [getBit, bor, isOneMask, isZeroMask,
             BitVec.getLsbD_and, BitVec.getLsbD_or, BitVec.getLsbD_not, hi, decide_true, Bool.true_and]
  cases a.val.getLsbD i <;> cases a.xz.getLsbD i <;>
  cases b.val.getLsbD i <;> cases b.xz.getLsbD i <;> rfl

/-- 证明多比特按位异或在任意有效位 `i < w` 上严格等价于 1-bit `Logic4.bxor`。 -/
theorem getBit_bxor {w : Nat} (a b : FourVec w) (i : Nat) (hi : i < w) :
    (a ^^^ b).getBit i = (a.getBit i ^^^ b.getBit i) := by
  change (bxor a b).getBit i = Logic4.bxor (a.getBit i) (b.getBit i)
  simp only [getBit, bxor, BitVec.getLsbD_and, BitVec.getLsbD_or,
             BitVec.getLsbD_xor, BitVec.getLsbD_not, hi, decide_true, Bool.true_and]
  cases a.val.getLsbD i <;> cases a.xz.getLsbD i <;>
  cases b.val.getLsbD i <;> cases b.xz.getLsbD i <;> rfl

/-- 证明多比特三态线网决议在任意有效位 `i < w` 上严格等价于 1-bit `Logic4.wireResolve`。 -/
theorem getBit_wireResolve {w : Nat} (a b : FourVec w) (i : Nat) (hi : i < w) :
    (wireResolve a b).getBit i = Logic4.wireResolve (a.getBit i) (b.getBit i) := by
  simp only [getBit, wireResolve, isZMask, isOneMask, isZeroMask,
             BitVec.getLsbD_and, BitVec.getLsbD_or, BitVec.getLsbD_not, hi, decide_true, Bool.true_and]
  cases a.val.getLsbD i <;> cases a.xz.getLsbD i <;>
  cases b.val.getLsbD i <;> cases b.xz.getLsbD i <;> rfl

end FourVec

/-- 贴近硬件固定位宽声明习惯的无符号标签四态位向量别名（如 `LogicVec 8`）。 -/
abbrev LogicVec (w : Nat) : Type := FourVec w

end Verilog05
