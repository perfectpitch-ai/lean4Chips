/-
  Verilog05.Basic.Ops
  完整实现 IEEE Std 1364-2005 第 5 章的四态向量运算集：
  - 一元归约（&, ~&, |, ~|, ^, ~^）与逻辑运算（!, &&, ||）
  - 相等比较（==, !=, ===, !==, casez/casex 通配匹配）与关系比较（无符号/有符号 <, <=, >, >=）
  - 逻辑与算术移位（<<, >>, >>>）
  - 二补数算术（+, -, *, /, %，严格满足 X/Z 全向量传染、除零产 X 与 srem 向零截断取余）
  - 四态条件选择（cond ? t : f）
  - 动态位选择 / 动态 `+:` 与 `-:` 部分选择（越界位与未知索引严格产出 'bx）及局部切片覆写
-/
import Verilog05.Basic.FourVec

namespace Verilog05
namespace FourVec

/-! ### 1. 一元归约（Reduction）与逻辑运算（Logical） -/

/-- 辅助函数：编译期可展开的 `BitVec` 奇偶异或归约（便于 `simp` + `bv_decide` 直接展开为异或电路）。 -/
@[simp] def parityRec {w : Nat} (x : BitVec w) : Nat → Bool
  | 0     => false
  | k + 1 => xor (x.getLsbD k) (parityRec x k)

@[simp] def parityBV {w : Nat} (x : BitVec w) : Bool :=
  parityRec x w

/-- IEEE 1364-2005 第 5.1.11 节：归约与（`&a`）。存在确定 `0` 位则为 `1'b0`；全为确定 `1` 则为 `1'b1`；否则为 `1'bx`。 -/
@[simp] def redAnd {w : Nat} (a : FourVec w) : FourVec 1 :=
  -- 若存在至少一位确定 `0`，则由与门吸收律最终结果必确定为 `0`
  let hasZero : Bool := a.isZeroMask != 0#w
  -- 若全部 `w` 位均为确定 `1`，结果确定为 `1`
  let allOne  : Bool := a.isOneMask == BitVec.allOnes w
  -- 其余情况（无确定 `0` 但混有 `x`/`z`）结果为 `1'bx` `(val = 0, xz = 1)`
  { val := bif allOne then 1#1 else 0#1,
    xz  := bif (hasZero || allOne) then 0#1 else 1#1 }

/-- 归约与非（`~&a`）。 -/
@[simp] def redNand {w : Nat} (a : FourVec w) : FourVec 1 :=
  bnot (redAnd a)

/-- IEEE 1364-2005 第 5.1.11 节：归约或（`|a`），同时对应条件表达式真值测试。 -/
@[simp] def redOr {w : Nat} (a : FourVec w) : FourVec 1 :=
  -- 若存在至少一位确定 `1`，则由或门吸收律结果确定为 `1`
  let hasOne  : Bool := a.isOneMask != 0#w
  -- 若全部 `w` 位均为确定 `0`，结果确定为 `0`；否则（仅含 `0` 与 `x`/`z`）结果为 `1'bx`
  let allZero : Bool := a.isZeroMask == BitVec.allOnes w
  { val := bif hasOne then 1#1 else 0#1,
    xz  := bif (hasOne || allZero) then 0#1 else 1#1 }

/-- 归约或非（`~|a`）。 -/
@[simp] def redNor {w : Nat} (a : FourVec w) : FourVec 1 :=
  bnot (redOr a)

/-- IEEE 1364-2005 第 5.1.11 节：归约异或（`^a`）。任一位含 `x`/`z` 则返回 `1'bx`。 -/
@[simp] def redXor {w : Nat} (a : FourVec w) : FourVec 1 :=
  -- 异或无吸收元：必须全向量不含任何 `x`/`z`（`clean = true`）结果才为二值奇偶校验位 `p`
  let clean : Bool := a.xz == 0#w
  let p     : Bool := parityBV a.val
  { val := bif (clean && p) then 1#1 else 0#1,
    xz  := bif clean then 0#1 else 1#1 }

/-- 归约同或（`~^a` / `^~a`）。 -/
@[simp] def redXnor {w : Nat} (a : FourVec w) : FourVec 1 :=
  bnot (redXor a)

/-- 逻辑真值归一化（等价于 `redOr`）。 -/
@[simp] def toTruth {w : Nat} (a : FourVec w) : FourVec 1 :=
  redOr a

/-- IEEE 1364-2005 第 5.1.9 节：逻辑非（`!a`）。 -/
@[simp] def lnot {w : Nat} (a : FourVec w) : FourVec 1 :=
  bnot (redOr a)

/-- IEEE 1364-2005 第 5.1.9 节：逻辑与（`a && b`），其中确定假（全 `0`）可吸收另一侧的 `x`/`z`。 -/
@[simp] def land {w₁ w₂ : Nat} (a : FourVec w₁) (b : FourVec w₂) : FourVec 1 :=
  band (redOr a) (redOr b)

/-- IEEE 1364-2005 第 5.1.9 节：逻辑或（`a || b`），其中确定真（含确定 `1`）可吸收另一侧的 `x`/`z`。 -/
@[simp] def lor {w₁ w₂ : Nat} (a : FourVec w₁) (b : FourVec w₂) : FourVec 1 :=
  bor (redOr a) (redOr b)

/-! ### 2. 相等比较、全等比较、`casez`/`casex` 匹配与关系大小比较 -/

/-- IEEE 1364-2005 第 5.1.8 节：逻辑相等（`a == b`）。
    若存在任一双方均为二值且不相等的位，返回确定 `1'b0`；全二值且相等返回 `1'b1`；否则返回 `1'bx`。 -/
@[simp] def veq {w : Nat} (a b : FourVec w) : FourVec 1 :=
  -- `anyXZ`：两操作数中是否至少存在一位 `x` 或 `z`
  let anyXZ   : Bool := (a.xz ||| b.xz) != 0#w
  -- `defDiff`：在双方均为确定二值的位置（掩码 `~~~(a.xz ||| b.xz)`）上，是否存在至少一位 `a.val ≠ b.val`！
  -- 关键边界：即便其他位含 `x`，只要 `defDiff = true`（如 `4'b10x0 == 4'b0000` 的最高位 `1 ≠ 0`），
  -- 硬件相等比较器即可断定二者绝不可能相等，必须输出确定 `1'b0` `(val = 0, xz = 0)` 而非 `1'bx`！
  let defDiff : Bool := ((a.val ^^^ b.val) &&& ~~~(a.xz ||| b.xz)) != 0#w
  { val := bif (!defDiff && !anyXZ) then 1#1 else 0#1,
    xz  := bif (!defDiff && anyXZ)  then 1#1 else 0#1 }

/-- 逻辑不等（`a != b`）。 -/
@[simp] def vne {w : Nat} (a b : FourVec w) : FourVec 1 :=
  bnot (veq a b)

/-- IEEE 1364-2005 第 5.1.8 节：四态字面全等（`a === b`），精确比较 `0, 1, x, z`，永不产出 `x`。 -/
@[simp] def caseEq {w : Nat} (a b : FourVec w) : FourVec 1 :=
  { val := BitVec.ofBool (a.val == b.val && a.xz == b.xz), xz := 0#1 }

/-- 四态字面不全等（`a !== b`）。 -/
@[simp] def caseNe {w : Nat} (a b : FourVec w) : FourVec 1 :=
  bnot (caseEq a b)

/-- IEEE 1364-2005 第 9.5.1 节：`casez` 分支匹配判定（返回 `Bool`）：
    任何在 `sel` 或 `pat` 中为 `z`（含字面量 `?`）的位均视作不关心位（Don't-care），其余位做四态精确比较。 -/
@[simp] def casezMatch {w : Nat} (sel pat : FourVec w) : Bool :=
  -- 凡 `sel` 或 `pat` 为 `z` `(1, 1)` 的位均无需比较；取反得到必须精确匹配的关心位掩码 `care`
  let care := ~~~(sel.isZMask ||| pat.isZMask)
  -- 在所有 `care` 位上，要求 `val` 平面与 `xz` 平面同时逐位完全一致
  (((sel.val ^^^ pat.val) &&& care) == 0#w) && (((sel.xz ^^^ pat.xz) &&& care) == 0#w)

/-- IEEE 1364-2005 第 9.5.1 节：`casex` 分支匹配判定（返回 `Bool`）：
    任何在 `sel` 或 `pat` 中为 `x` 或 `z`（即 `xz = 1`，含 `?`）的位均视作不关心位，仅比较双方均为确定二值的位。 -/
@[simp] def casexMatch {w : Nat} (sel pat : FourVec w) : Bool :=
  let care := ~~~(sel.xz ||| pat.xz)
  ((sel.val ^^^ pat.val) &&& care) == 0#w

/-- 无符号小于（`a < b`）：任一端含 `x`/`z` 位时按 IEEE 1364-2005 第 5.1.7 节返回 `1'bx`。 -/
@[simp] def ult {w : Nat} (a b : FourVec w) : FourVec 1 :=
  let clean : Bool := (a.xz ||| b.xz) == 0#w
  { val := bif (clean && a.val.ult b.val) then 1#1 else 0#1,
    xz  := bif clean then 0#1 else 1#1 }

/-- 无符号小于等于（`a <= b`）。 -/
@[simp] def ule {w : Nat} (a b : FourVec w) : FourVec 1 :=
  let clean : Bool := (a.xz ||| b.xz) == 0#w
  { val := bif (clean && a.val.ule b.val) then 1#1 else 0#1,
    xz  := bif clean then 0#1 else 1#1 }

/-- 无符号大于（`a > b`）。 -/
@[simp] def ugt {w : Nat} (a b : FourVec w) : FourVec 1 := ult b a

/-- 无符号大于等于（`a >= b`）。 -/
@[simp] def uge {w : Nat} (a b : FourVec w) : FourVec 1 := ule b a

/-- 二补数有符号小于（`signed a < signed b`）。 -/
@[simp] def slt {w : Nat} (a b : FourVec w) : FourVec 1 :=
  let clean : Bool := (a.xz ||| b.xz) == 0#w
  { val := bif (clean && a.val.slt b.val) then 1#1 else 0#1,
    xz  := bif clean then 0#1 else 1#1 }

/-- 二补数有符号小于等于（`signed a <= signed b`）。 -/
@[simp] def sle {w : Nat} (a b : FourVec w) : FourVec 1 :=
  let clean : Bool := (a.xz ||| b.xz) == 0#w
  { val := bif (clean && a.val.sle b.val) then 1#1 else 0#1,
    xz  := bif clean then 0#1 else 1#1 }

/-- 二补数有符号大于（`signed a > signed b`）。 -/
@[simp] def sgt {w : Nat} (a b : FourVec w) : FourVec 1 := slt b a

/-- 二补数有符号大于等于（`signed a >= signed b`）。 -/
@[simp] def sge {w : Nat} (a b : FourVec w) : FourVec 1 := sle b a

/-! ### 3. 移位运算（`<<`, `>>`, `<<<`, `>>>`） -/

/-- IEEE 1364-2005 第 5.1.12 节：左移（`a << sh` 与 `a <<< sh`）。
    - 若移位量 `sh` 含 `x`/`z`：输出全 `x`；
    - 若移位量确定：输入中的 `z` 先归一为 `x`，随后 `val` 与 `xz` 同步左移（保持局部 `x` 位的平移位置，低位补确定 `0`）。 -/
@[simp] def shl {w m : Nat} (a : FourVec w) (sh : FourVec m) : FourVec w :=
  let a' := a.zToX
  let shClean : Bool := sh.xz == 0#m
  { val := bif shClean then a'.val <<< sh.val else 0#w,
    xz  := bif shClean then a'.xz  <<< sh.val else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.12 节：逻辑右移（`a >> sh`，以及无符号上下文下的 `a >>> sh`），高位永远补确定 `0`。 -/
@[simp] def ushr {w m : Nat} (a : FourVec w) (sh : FourVec m) : FourVec w :=
  let a' := a.zToX
  let shClean : Bool := sh.xz == 0#m
  { val := bif shClean then a'.val >>> sh.val else 0#w,
    xz  := bif shClean then a'.xz  >>> sh.val else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.12 节：有符号上下文下的算术右移（`signed a >>> sh`）。
    先将 `z` 归一为 `x`，再对双平面同步执行算术右移（若原符号位为 `0`/`1`/`x`，移入的高位自动补对应的 `0`/`1`/`x`）。 -/
@[simp] def sshr {w m : Nat} (a : FourVec w) (sh : FourVec m) : FourVec w :=
  let a' := a.zToX
  let shClean : Bool := sh.xz == 0#m
  { val := bif shClean then a'.val.sshiftRight' sh.val else 0#w,
    xz  := bif shClean then a'.xz.sshiftRight'  sh.val else BitVec.allOnes w }

/-! ### 4. 二补数四态算术运算（`+`, `-`, `*`, `/`, `%`） -/

/-- IEEE 1364-2005 第 5.1.5 节：一元二补数取负（`-a`）。 -/
@[simp] def neg {w : Nat} (a : FourVec w) : FourVec w :=
  let clean : Bool := a.xz == 0#w
  { val := bif clean then -a.val else 0#w,
    xz  := bif clean then 0#w else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.5 节：四态加法（`a + b`），任一端含 `x`/`z` 位则整条结果全传染为 `x`。 -/
@[simp] def add {w : Nat} (a b : FourVec w) : FourVec w :=
  let clean : Bool := (a.xz ||| b.xz) == 0#w
  { val := bif clean then a.val + b.val else 0#w,
    xz  := bif clean then 0#w else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.5 节：四态减法（`a - b`）。 -/
@[simp] def sub {w : Nat} (a b : FourVec w) : FourVec w :=
  let clean : Bool := (a.xz ||| b.xz) == 0#w
  { val := bif clean then a.val - b.val else 0#w,
    xz  := bif clean then 0#w else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.5 节：四态乘法（`a * b`）。 -/
@[simp] def mul {w : Nat} (a b : FourVec w) : FourVec w :=
  let clean : Bool := (a.xz ||| b.xz) == 0#w
  { val := bif clean then a.val * b.val else 0#w,
    xz  := bif clean then 0#w else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.5 节：无符号除法（`a / b`），含 `x`/`z` 或除数为 `0` 时精确输出全 `x`。 -/
@[simp] def udiv {w : Nat} (a b : FourVec w) : FourVec w :=
  let ok : Bool := ((a.xz ||| b.xz) == 0#w) && (b.val != 0#w)
  { val := bif ok then a.val / b.val else 0#w,
    xz  := bif ok then 0#w else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.5 节：有符号向零截断除法（`signed a / signed b`），除数为 `0` 时输出全 `x`。 -/
@[simp] def sdiv {w : Nat} (a b : FourVec w) : FourVec w :=
  let ok : Bool := ((a.xz ||| b.xz) == 0#w) && (b.val != 0#w)
  { val := bif ok then a.val.sdiv b.val else 0#w,
    xz  := bif ok then 0#w else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.5 节：无符号取余（`a % b`），除数为 `0` 时输出全 `x`。 -/
@[simp] def urem {w : Nat} (a b : FourVec w) : FourVec w :=
  let ok : Bool := ((a.xz ||| b.xz) == 0#w) && (b.val != 0#w)
  { val := bif ok then a.val % b.val else 0#w,
    xz  := bif ok then 0#w else BitVec.allOnes w }

/-- IEEE 1364-2005 第 5.1.5 节：有符号取余（`signed a % signed b`）。
    必须使用向零截断余数 `BitVec.srem`（余数符号与被除数 `a` 一致），除数为 `0` 时输出全 `x`。 -/
@[simp] def srem {w : Nat} (a b : FourVec w) : FourVec w :=
  let ok : Bool := ((a.xz ||| b.xz) == 0#w) && (b.val != 0#w)
  { val := bif ok then a.val.srem b.val else 0#w,
    xz  := bif ok then 0#w else BitVec.allOnes w }

instance {w : Nat} : Neg (FourVec w) := ⟨neg⟩
instance {w : Nat} : Add (FourVec w) := ⟨add⟩
instance {w : Nat} : Sub (FourVec w) := ⟨sub⟩
instance {w : Nat} : Mul (FourVec w) := ⟨mul⟩

@[simp] theorem neg_eq {w : Nat} (a : FourVec w) : -a = neg a := rfl
@[simp] theorem add_eq {w : Nat} (a b : FourVec w) : a + b = add a b := rfl
@[simp] theorem sub_eq {w : Nat} (a b : FourVec w) : a - b = sub a b := rfl
@[simp] theorem mul_eq {w : Nat} (a b : FourVec w) : a * b = mul a b := rfl

/-! ### 5. 四态条件多路选择（`cond ? t : f`） -/

/-- IEEE 1364-2005 第 5.1.13 节：四态三目条件选择（`cond ? t : f`）。
    条件确定时保持原分支值（保留三态 `z`）；条件为 `x`/`z` 时逐位合并双分支（相同确定位保留，不同位置 `x`）。 -/
@[simp] def mux {wc w : Nat} (cond : FourVec wc) (t f : FourVec w) : FourVec w :=
  -- 第 1 步：将任意位宽条件向量按归约或浓缩为 1-bit 四态真值 `c`
  let c := cond.redOr
  -- 第 2 步：预计算当条件未知（`c = 1'bx`）时的双分支保守合并结果（对标 `Logic4.muxMerge`）：
  -- 仅当 `t` 与 `f` 在某位同为确定 `1` 时保留 `1`，同为确定 `0` 时保留 `0`，其余（含 `z` 或两侧不同）均置 `'x'`
  let both1 := t.isOneMask &&& f.isOneMask
  let both0 := t.isZeroMask &&& f.isZeroMask
  -- 第 3 步：使用字段内 `bif` 选择（避免结构体外层 `ite` 阻塞 `bv_decide`）：
  -- 当 `c.xz == 0#1` 时条件确定，原样返回 `t` 或 `f`（完整保留原分支中的高阻 `z` 态！）；否则返回合并态
  { val := bif c.xz == 0#1 then (bif c.val == 1#1 then t.val else f.val) else both1,
    xz  := bif c.xz == 0#1 then (bif c.val == 1#1 then t.xz  else f.xz)  else ~~~(both0 ||| both1) }

/-! ### 6. 动态索引位选择、`+:` / `-:` 部分选择与局部切片覆写 -/

/-- 对 `simp` 与 `bv_decide` 友好的位宽取最大值函数（具体常数下直接由 `if` 归约为字面自然数，避免残留 `Nat.max`）。 -/
@[simp] def maxW (w₁ w₂ : Nat) : Nat :=
  if w₁ ≤ w₂ then w₂ else w₁

/-- 动态递增部分选择 `a[base +: len]`（适用于已归一化为 `[w-1:0]` 的向量，`base` 按无符号索引解释）：
    - 纯 `BitVec` 实现（不绕道 `.toNat`，原生兼容 `bv_decide`）；
    - 当 `base` 含 `x`/`z` 时返回 `allX len`；
    - 当部分或全部索引越出 `w` 上界时，越界位严格按 IEEE 1364-2005 第 5.2.1 节填充 `'bx`。 -/
@[simp] def extractPlusSlice {w m : Nat} (len : Nat) (a : FourVec w) (base : FourVec m) : FourVec len :=
  -- 第 1 步：选取足以无溢出容纳 `base` 与向量总宽 `w` 的比较位宽 `cmpW`
  let cmpW    : Nat := maxW m (Nat.log2 w + 2)
  -- 检查起始索引 `base` 是否为确定二值且起始位置 `< w`（若 `base ≥ w` 或含 `x`/`z`，整段切片全越界/未知）
  let inBound : Bool := (base.xz == 0#m) && ((base.val.zeroExtend cmpW).ult (BitVec.ofNat cmpW w))
  -- 第 2 步：处理“部分越界”情形（例如 `w = 8, len = 4, base = 6` 时，低 2 位取 `a[7:6]`，高 2 位越界应为 `'bx`）！
  -- 我们将 `a` 扩展至 `padW = w + len` 位：
  --   • `valPad` 在高位 `[w + len - 1 : w]` 填 `0`；
  --   • `xzPad`  在高位 `[w + len - 1 : w]` 填全 `1`（即预置 `len` 个哨兵 `'bx'` 位 `(val=0, xz=1)`）！
  let padW    : Nat := w + len
  let valPad  : BitVec padW := a.val.zeroExtend padW
  let xzPad   : BitVec padW := a.xz.zeroExtend padW ||| (((BitVec.allOnes len).zeroExtend padW) <<< w)
  -- 第 3 步：右移 `base.val` 位并截取低 `len` 位——界内位自然落入低位，越出 `w` 的高位自动将哨兵 `'bx'` 移入窗口！
  let valSlice : BitVec len := (valPad >>> base.val).zeroExtend len
  let xzSlice  : BitVec len := (xzPad  >>> base.val).zeroExtend len
  { val := bif inBound then valSlice else 0#len,
    xz  := bif inBound then xzSlice  else BitVec.allOnes len }

/-- 动态单比特读取 `a[idx]`（越界或 `idx` 含 `x`/`z` 时精确返回 `1'bx`）。 -/
@[simp] def selectBit {w m : Nat} (a : FourVec w) (idx : FourVec m) : FourVec 1 :=
  extractPlusSlice 1 a idx

/-- 动态递减部分选择 `a[base -: len]`（提取 `[base : base - (len - 1)]`，下溢 `< 0` 或上溢 `≥ w` 的位均填 `'bx`）。 -/
@[simp] def extractMinusSlice {w m : Nat} (len : Nat) (a : FourVec w) (base : FourVec m) : FourVec len :=
  -- 巧妙化归技巧：`a[base -: len]` 等价于从索引 `base - (len - 1)` 起取 `len` 位，但当 `base < len - 1` 时低位会下溢 `< 0`！
  -- 我们在原向量 `a` 的低位侧前置 `lowPad = len - 1` 个哨兵 `'bx'` 位（通过整体左移 `lowPad` 并将低 `lowPad` 位的 `xz` 置 `1`）：
  -- 此时原索引 `base - (len - 1)` 恰好平移为非负偏移 `base`，直接复用 `extractPlusSlice len preVec base` 即可同时精确处理低位下溢与高位上溢！
  let lowPad : Nat := len - 1
  let preW   : Nat := w + lowPad
  let preVec : FourVec preW :=
    { val := (a.val.zeroExtend preW) <<< lowPad,
      xz  := ((a.xz.zeroExtend preW) <<< lowPad) ||| ((BitVec.allOnes lowPad).zeroExtend preW) }
  extractPlusSlice len preVec base

/-- 静态常量区间覆写（对应过程块内 `old[start + len - 1 : start] = rhs`）。 -/
@[simp] def updateSlice {w : Nat} (start len : Nat) (old : FourVec w) (rhs : FourVec len) : FourVec w :=
  -- 构造目标窗口 `[start + len - 1 : start]` 的 `1` 掩码 `mask` 与窗口外保留掩码 `clear = ~~~mask`
  let mask  : BitVec w := ((BitVec.allOnes len).zeroExtend w) <<< start
  let clear : BitVec w := ~~~mask
  -- 对 `val` 与 `xz` 双位平面同步执行“清零旧窗口 + 或入左移对齐的新值”读-改-写（Read-Modify-Write）
  { val := (old.val &&& clear) ||| (((rhs.val.zeroExtend w) <<< start) &&& mask),
    xz  := (old.xz  &&& clear) ||| (((rhs.xz.zeroExtend  w) <<< start) &&& mask) }

/-- 动态 `+:` 区间覆写（对应过程块内 `old[base +: len] = rhs`）：
    当 `base` 为确定二值时按位掩码精确更新目标窗口；当 `base` 含 `x`/`z` 时保守将整条目标向量置为 `allX w`。 -/
@[simp] def updatePlusSlice {w m : Nat} (len : Nat) (old : FourVec w) (base : FourVec m) (rhs : FourVec len) : FourVec w :=
  -- 检查动态写地址是否不含 `x`/`z`（若写索引未知，硬件无法确定哪一段被改写，,按保守语义整条寄存器污染为全 `'bx`）
  let baseClean : Bool := base.xz == 0#m
  -- 将宽度 `len` 的窗口掩码与待写入数据同步左移 `base.val` 位（若 `base ≥ w`，移出位自动消失，`clear` 全 `1` 保持原值不越界写坏）
  let mask      : BitVec w := ((BitVec.allOnes len).zeroExtend w) <<< base.val
  let clear     : BitVec w := ~~~mask
  let nextVal   : BitVec w := (old.val &&& clear) ||| (((rhs.val.zeroExtend w) <<< base.val) &&& mask)
  let nextXz    : BitVec w := (old.xz  &&& clear) ||| (((rhs.xz.zeroExtend  w) <<< base.val) &&& mask)
  { val := bif baseClean then nextVal else 0#w,
    xz  := bif baseClean then nextXz  else BitVec.allOnes w }

/-- 动态 `-:` 区间覆写（对应过程块内 `old[base -: len] = rhs`，更新 `[base : base - (len - 1)]`）：
    通过低位前置 `lowPad = len - 1` 个辅助对齐位做左移掩码覆写后再截取高 `w` 位，精确处理低位下溢截断与高位越界忽略；
    当 `base` 含 `x`/`z` 时保守将整条目标向量污染为 `allX w`。 -/
@[simp] def updateMinusSlice {w m : Nat} (len : Nat) (old : FourVec w) (base : FourVec m) (rhs : FourVec len) : FourVec w :=
  -- 检查动态写索引是否不含 `x`/`z`（若索引未知则整条目标向量保守置为全 `'bx`）
  let baseClean : Bool := base.xz == 0#m
  -- 在原向量低位侧前置 `lowPad = len - 1` 个辅助对齐位，使 `base - (len - 1)` 平移为非负左移量 `base.val`
  let lowPad    : Nat  := len - 1
  let extW      : Nat  := w + lowPad
  let oldPadVal : BitVec extW := (old.val.zeroExtend extW) <<< lowPad
  let oldPadXz  : BitVec extW := (old.xz.zeroExtend  extW) <<< lowPad
  -- 在扩展宽度 `extW` 上构造目标窗口掩码并执行双平面读-改-写（低位下溢落入 `[0, lowPad)`，高位上溢自然移出 `extW`）
  let mask      : BitVec extW := ((BitVec.allOnes len).zeroExtend extW) <<< base.val
  let clear     : BitVec extW := ~~~mask
  let updVal    : BitVec extW := (oldPadVal &&& clear) ||| (((rhs.val.zeroExtend extW) <<< base.val) &&& mask)
  let updXz     : BitVec extW := (oldPadXz  &&& clear) ||| (((rhs.xz.zeroExtend  extW) <<< base.val) &&& mask)
  -- 剥离低位 `lowPad` 个辅助位，还原出高 `w` 位真实寄存器更新结果
  { val := bif baseClean then updVal.extractLsb' lowPad w else 0#w,
    xz  := bif baseClean then updXz.extractLsb'  lowPad w else BitVec.allOnes w }

/-- 有符号动态递增部分选择 `a[signed_base +: len]`（遵循 IEEE 1364-2005 第 5.2.1 节有符号索引越界语义）：
    - 当 `signed_base < 0` 或越出 `w` 上界时，所有落在 `[0, w)` 之外的位精确填充 `'bx`（绝不将负数二补数误作大正数访问高位！）；
    - 纯 `BitVec` 符号扩展与前置哨兵移位实现，零 `.toNat` 开销，100% 兼容 `bv_decide`。 -/
@[simp] def extractPlusSliceSigned {w m : Nat} (len : Nat) (a : FourVec w) (base : FourVec m) : FourVec len :=
  let lowPad  : Nat := len - 1
  let preW    : Nat := w + lowPad
  -- 多留 1 位符号裕量，确保 `base.val.signExtend cmpW + lowPad` 在二补数下绝不发生有符号溢出
  let cmpW    : Nat := maxW m (Nat.log2 (preW + 1) + 2) + 1
  let shBase  : BitVec cmpW := base.val.signExtend cmpW + BitVec.ofNat cmpW lowPad
  -- `-lowPad ≤ signed(base) < w` 当且仅当无溢出平移值 `shBase` 作为无符号数满足 `0 ≤ shBase < preW`
  let inBound : Bool := (base.xz == 0#m) && (shBase.ult (BitVec.ofNat cmpW preW))
  let padW    : Nat := preW + len
  let valPad  : BitVec padW := (a.val.zeroExtend padW) <<< lowPad
  let lowMask : BitVec padW := (BitVec.allOnes lowPad).zeroExtend padW
  let hiMask  : BitVec padW := ((BitVec.allOnes len).zeroExtend padW) <<< preW
  let xzPad   : BitVec padW := ((a.xz.zeroExtend padW) <<< lowPad) ||| lowMask ||| hiMask
  let valSlice : BitVec len := (valPad >>> shBase).zeroExtend len
  let xzSlice  : BitVec len := (xzPad  >>> shBase).zeroExtend len
  { val := bif inBound then valSlice else 0#len,
    xz  := bif inBound then xzSlice  else BitVec.allOnes len }

/-- 有符号动态单比特读取 `a[signed_idx]`（当 `signed_idx < 0`、`≥ w` 或含 `x`/`z` 时严格返回 `1'bx`）。 -/
@[simp] def selectBitSigned {w m : Nat} (a : FourVec w) (idx : FourVec m) : FourVec 1 :=
  extractPlusSliceSigned 1 a idx

/-- 有符号动态递减部分选择 `a[signed_base -: len]`（提取 `[signed_base : signed_base - (len - 1)]`）：
    低位前置 `lowPad = len - 1` 个哨兵 `'bx'` 位后，起始位置 `signed_base - lowPad` 直接对应 `base.val.signExtend cmpW`。 -/
@[simp] def extractMinusSliceSigned {w m : Nat} (len : Nat) (a : FourVec w) (base : FourVec m) : FourVec len :=
  let lowPad  : Nat := len - 1
  let preW    : Nat := w + lowPad
  let cmpW    : Nat := maxW m (Nat.log2 (preW + 1) + 2) + 1
  let bExt    : BitVec cmpW := base.val.signExtend cmpW
  let inBound : Bool := (base.xz == 0#m) && (bExt.ult (BitVec.ofNat cmpW preW))
  let padW    : Nat := preW + len
  let valPad  : BitVec padW := (a.val.zeroExtend padW) <<< lowPad
  let lowMask : BitVec padW := (BitVec.allOnes lowPad).zeroExtend padW
  let hiMask  : BitVec padW := ((BitVec.allOnes len).zeroExtend padW) <<< preW
  let xzPad   : BitVec padW := ((a.xz.zeroExtend padW) <<< lowPad) ||| lowMask ||| hiMask
  let valSlice : BitVec len := (valPad >>> bExt).zeroExtend len
  let xzSlice  : BitVec len := (xzPad  >>> bExt).zeroExtend len
  { val := bif inBound then valSlice else 0#len,
    xz  := bif inBound then xzSlice  else BitVec.allOnes len }

/-- 有符号动态 `+:` 区间覆写 `old[signed_base +: len] = rhs`：
    负越界与正越界位均被安全裁切忽略（绝不误写高位），`base` 含 `x`/`z` 时整条目标向量污染为 `allX w`。 -/
@[simp] def updatePlusSliceSigned {w m : Nat} (len : Nat) (old : FourVec w) (base : FourVec m) (rhs : FourVec len) : FourVec w :=
  let baseClean : Bool := base.xz == 0#m
  let lowPad    : Nat  := len - 1
  let extW      : Nat  := w + lowPad
  let cmpW      : Nat  := maxW m (Nat.log2 (extW + 1) + 2) + 1
  let shBase    : BitVec cmpW := base.val.signExtend cmpW + BitVec.ofNat cmpW lowPad
  let inWindow  : Bool := shBase.ult (BitVec.ofNat cmpW extW)
  let oldPadVal : BitVec extW := (old.val.zeroExtend extW) <<< lowPad
  let oldPadXz  : BitVec extW := (old.xz.zeroExtend  extW) <<< lowPad
  let mask      : BitVec extW := ((BitVec.allOnes len).zeroExtend extW) <<< shBase
  let clear     : BitVec extW := ~~~mask
  let updVal    : BitVec extW := (oldPadVal &&& clear) ||| (((rhs.val.zeroExtend extW) <<< shBase) &&& mask)
  let updXz     : BitVec extW := (oldPadXz  &&& clear) ||| (((rhs.xz.zeroExtend  extW) <<< shBase) &&& mask)
  { val := bif baseClean then (bif inWindow then updVal.extractLsb' lowPad w else old.val) else 0#w,
    xz  := bif baseClean then (bif inWindow then updXz.extractLsb'  lowPad w else old.xz)  else BitVec.allOnes w }

/-- 有符号动态 `-:` 区间覆写 `old[signed_base -: len] = rhs`。 -/
@[simp] def updateMinusSliceSigned {w m : Nat} (len : Nat) (old : FourVec w) (base : FourVec m) (rhs : FourVec len) : FourVec w :=
  let baseClean : Bool := base.xz == 0#m
  let lowPad    : Nat  := len - 1
  let extW      : Nat  := w + lowPad
  let cmpW      : Nat  := maxW m (Nat.log2 (extW + 1) + 2) + 1
  let bExt      : BitVec cmpW := base.val.signExtend cmpW
  let inWindow  : Bool := bExt.ult (BitVec.ofNat cmpW extW)
  let oldPadVal : BitVec extW := (old.val.zeroExtend extW) <<< lowPad
  let oldPadXz  : BitVec extW := (old.xz.zeroExtend  extW) <<< lowPad
  let mask      : BitVec extW := ((BitVec.allOnes len).zeroExtend extW) <<< bExt
  let clear     : BitVec extW := ~~~mask
  let updVal    : BitVec extW := (oldPadVal &&& clear) ||| (((rhs.val.zeroExtend extW) <<< bExt) &&& mask)
  let updXz     : BitVec extW := (oldPadXz  &&& clear) ||| (((rhs.xz.zeroExtend  extW) <<< bExt) &&& mask)
  { val := bif baseClean then (bif inWindow then updVal.extractLsb' lowPad w else old.val) else 0#w,
    xz  := bif baseClean then (bif inWindow then updXz.extractLsb'  lowPad w else old.xz)  else BitVec.allOnes w }

end FourVec
end Verilog05
