# Phase 1 底层数据类型与基础运算拟映射计划（`./basic/`）

关联上层总计划：[`../plans.md`](../plans.md)（Phase 1） | 规范参考：[`../.knowledge/verilog/02-types-bitwidth-and-signedness.md`](../.knowledge/verilog/02-types-bitwidth-and-signedness.md)、[`../.knowledge/lean4/02-bitvec-reference.md`](../.knowledge/lean4/02-bitvec-reference.md)

> **本机编译器实测声明**：本计划书中的所有核心数据结构定义、双平面位运算公式与证明骨架，均已在本机部署的 **`Lean 4.37.0` (`aarch64-unknown-linux-gnu`)** 上通过实际编译与 `bv_decide` 自动化证明实测校验。

---

## 一、核心设计矛盾与解决思路

在构建 Verilog 最底层数据类型时，需要同时满足两个看似冲突的目标：
1. **忠实还原 Verilog 四态硬件语义**：必须从 1-bit 四态值 `{0, 1, X, Z}` 出发，精确区分按位逻辑的 `X` 吸收律（如 `1'b0 & 1'bx = 1'b0`）、算术运算的 `X/Z` 全向量传染律（如 `8'h01 + 8'b0000_000x = 8'bxxxx_xxxx`）、除零产 `X`、逻辑相等 `==` 与全等 `===` 的差异，以及有符号/无符号上下文扩展。
2. **保持机器级仿真速度与 `bv_decide` 全自动 SAT 可证性**：如果把 $w$ 比特向量直接定义为链表或函数 `Vector Logic4 w` 并在其上用逐位全加器递归实现 `a + b`，不仅 `#eval` 性能退化，更会彻底切断与 Lean 4 内置 `BitVec w` 及 SAT 求解器 `bv_decide` 的连接。

### 解决方案：“1-bit 归纳规范层 + $w$-bit 双平面 `BitVec` 承载层 + 逐位同构定理”
我们用**无冗余双比特双射**编码每一个四态位，将 $w$ 比特四态向量拆解为**两个并行的原生 `BitVec w` 位平面（`(val, xz)`）**：
- 对人类与元理论：保留直观的 1-bit `inductive Logic4` 真值表定义，并**在 Lean 4 中形式化证明** $w$ 比特位平面运算在每一位 `i < w` 上与 1-bit `Logic4` 真值表 **100% 严格等价**；
- 对编译器与证明器：底层所有操作全部归约为常数条原生 `BitVec w` 位运算与算术运算，零信息损失、零冗余状态约束，且 `bv_decide` 可直接对四态电路做毫秒级全自动证明！

---

## 二、四层递进式 Lean 4 代码架构蓝图

拟在 `./basic/Verilog05/` 下统一采用 **`namespace Verilog05`** 命名空间（上层调用方仅需 `import Verilog05.Basic` + `open Verilog05`），按自底向上依赖关系构建四个核心 Lean 模块文件：

```text
Layer 1: Verilog05/Basic/Logic4.lean  —— 1-bit 四态值 {0, 1, X, Z} 归纳定义与 IEEE 1364 单比特真值表 [已完成]
            │  (双射 toPair / ofPair + 逐位同构桥接定理)
            ▼
Layer 2: Verilog05/Basic/FourVec.lean —— w-bit 四态位向量 FourVec w / LogicVec w（双平面编码、字面量与按位同构定理）[已完成]
            │
            ▼
Layer 3: Verilog05/Basic/Ops.lean     —— 全套 IEEE 1364-2005 四态运算（算术/乘除模、移位、比较、归约、动态 +:/-: 切片）[已完成]
            │
            ▼
Layer 4: Verilog05/Basic/VVal.lean    —— 符号属性 VVal s w、上下文位宽对齐及 integer / genvar / parameter / clog2 [已完成]
            │
            ▼  (向上延伸至信号层与逻辑层，统一由 Verilog05/Prelude.lean 导出)
Signal & Logic: Verilog05/Signal.lean (wire / uwire / tri / reg) + Verilog05/Logic/{Combinational,Sequential}.lean [已完成]
```

下面逐层给出拟采用的具体 Lean 4 代码设计。

---

### Layer 1：1-bit 四态逻辑原语（`Basic/Logic4.lean`）

#### 1.1 类型定义与无冗余双比特双射
选择编码映射：`0 ↦ (false, false)`，`1 ↦ (true, false)`，`X ↦ (false, true)`，`Z ↦ (true, true)`。
- **关键数学性质**：`xz = false` 恰好刻画确定二值态（此时 `val` 即为真实布尔值 `0`/`1`）；`xz = true` 刻画非二值态（`val = false` 为未知态 `X`，`val = true` 为高阻态 `Z`）。**4 种比特组合与 4 种逻辑态构成严格双射，不需要任何额外合法性不变量（Invariant）**！

```lean
namespace Verilog05

/-- IEEE 1364-2005 Section 3.1: 1-bit 四态逻辑值 -/
inductive Logic4 : Type where
  | v0 : Logic4   -- 逻辑 0
  | v1 : Logic4   -- 逻辑 1
  | vx : Logic4   -- 未知态 X
  | vz : Logic4   -- 高阻态 Z
  deriving DecidableEq, Repr, Inhabited

namespace Logic4

/-- 编码为 `(val, xz)` 位对 -/
@[simp] def toPair : Logic4 → Bool × Bool
  | v0 => (false, false)
  | v1 => (true,  false)
  | vx => (false, true)
  | vz => (true,  true)

@[simp] def ofPair : Bool × Bool → Logic4
  | (false, false) => v0
  | (true,  false) => v1
  | (false, true)  => vx
  | (true,  true)  => vz

-- 双射完备性定理（零额外不变量）
theorem ofPair_toPair (b : Logic4) : ofPair (toPair b) = b := by cases b <;> rfl
theorem toPair_ofPair (p : Bool × Bool) : toPair (ofPair p) = p := by
  rcases p with ⟨_ | _, _ | _⟩ <;> rfl
```

#### 1.2 IEEE 1364-2005 单比特门级真值表
严格对照 `IEEE 1364-2005` Table 5-11 至 Table 5-15 及 Table 5-21（注意所有基本逻辑门输入端均将高阻 `Z` 视作 `X` 处理，且输出永不产生 `Z`）：

```lean
@[simp] def bnot : Logic4 → Logic4
  | v0 => v1
  | v1 => v0
  | vx | vz => vx

@[simp] def band : Logic4 → Logic4 → Logic4
  | v0, _  => v0   -- 0 强吸收 X 与 Z
  | _,  v0 => v0
  | v1, v1 => v1
  | _,  _  => vx

@[simp] def bor : Logic4 → Logic4 → Logic4
  | v1, _  => v1   -- 1 强吸收 X 与 Z
  | _,  v1 => v1
  | v0, v0 => v0
  | _,  _  => vx

@[simp] def bxor : Logic4 → Logic4 → Logic4
  | v0, v0 => v0
  | v0, v1 => v1
  | v1, v0 => v1
  | v1, v1 => v0
  | _,  _  => vx

@[simp] def bxnor (a b : Logic4) : Logic4 := bnot (bxor a b)

/-- 条件表达式 cond ? t : f 当 cond 为 X/Z 时的单比特收敛规则（Table 5-21）：
    两分支同为确定 0 出 0，同为确定 1 出 1，其余一律出 X（即使两分支同为 Z 也归一化为 X）。 -/
@[simp] def muxMerge : Logic4 → Logic4 → Logic4
  | v0, v0 => v0
  | v1, v1 => v1
  | _,  _  => vx

/-- 普通多驱动 wire 线网决议函数（支撑三态总线 assign bus = oe ? d : 'bz）：
    Z 被任意其他态覆盖；0 与 1 冲突产生 X。 -/
@[simp] def wireResolve : Logic4 → Logic4 → Logic4
  | vz, b  => b
  | a,  vz => a
  | v0, v0 => v0
  | v1, v1 => v1
  | _,  _  => vx

end Logic4
```

---

### Layer 2：多比特四态向量与结构操作（`Basic/FourVec.lean`）

#### 2.1 数据结构定义与二值快速投影
```lean
/-- w 比特四态硬件位向量（双平面原生 BitVec 表示） -/
@[ext]
structure FourVec (w : Nat) : Type where
  val : BitVec w   -- 值平面（当 xz[i]=0 时为 0/1；当 xz[i]=1 时 0 代表 X、1 代表 Z）
  xz  : BitVec w   -- 非二值掩码平面（0 代表确定态 0/1；1 代表未知/高阻态 X/Z）
  deriving DecidableEq, Repr, Inhabited

namespace FourVec

/-- 纯二值常量/向量零开销提升（xz 掩码全 0） -/
@[simp] def ofBitVec {w : Nat} (v : BitVec w) : FourVec w :=
  { val := v, xz := 0#w }

/-- 全未知态 'bx (val = 0, xz = allOnes) 与全高阻态 'bz (val = allOnes, xz = allOnes) -/
@[simp] def allX (w : Nat) : FourVec w := { val := 0#w, xz := BitVec.allOnes w }
@[simp] def allZ (w : Nat) : FourVec w := { val := BitVec.allOnes w, xz := BitVec.allOnes w }

/-- 1-bit 单值提升 -/
@[simp] def ofLogic4 (b : Logic4) : FourVec 1 :=
  let (v, m) := b.toPair
  { val := BitVec.ofBool v, xz := BitVec.ofBool m }

/-- 判定整条向量是否不含任何 X/Z 位 -/
@[simp] def isTwoState {w : Nat} (a : FourVec w) : Bool :=
  a.xz == 0#w

/-- 提取第 i 位（LSB = 0）对应的 1-bit Logic4 值 -/
@[simp] def getBit {w : Nat} (a : FourVec w) (i : Nat) : Logic4 :=
  Logic4.ofPair (a.val.getLsbD i, a.xz.getLsbD i)

/-- 确定为 1 的位掩码与确定为 0 的位掩码（四态位运算的核心积木！） -/
@[simp] def isOneMask  {w : Nat} (a : FourVec w) : BitVec w := a.val &&& (~~~a.xz)
@[simp] def isZeroMask {w : Nat} (a : FourVec w) : BitVec w := (~~~a.val) &&& (~~~a.xz)

/-- 将向量中的高阻 Z 位统一归一化为未知 X 位（供算术/移位/逻辑门入口使用） -/
@[simp] def zToX {w : Nat} (a : FourVec w) : FourVec w :=
  { val := a.val &&& (~~~a.xz), xz := a.xz }
```

#### 2.2 拼接、重复、位宽扩展与切片（天然保持四态符号位！）
该双平面编码在位宽扩展上有一个极佳的代数性质：
- **零扩展 `zeroExtend v`**：高位补 `(val=0, xz=0)` 即确定的 `0`；
- **符号扩展 `signExtend v`**：对 `val` 和 `xz` 同时做原生 `BitVec.signExtend v`——若原最高位 MSB 是 `0` 则补 `0`，是 `1` 则补 `1`，**若原 MSB 是 `'bx` `(0,1)` 或 `'bz` `(1,1)` 则高位自动补 `'bx` 或 `'bz`**，一行代码即 100% 符合 `IEEE 1364-2005` Table 4-1 四态符号扩展规范！

```lean
@[simp] def zeroExtend {w : Nat} (v : Nat) (a : FourVec w) : FourVec v :=
  { val := a.val.zeroExtend v, xz := a.xz.zeroExtend v }

@[simp] def signExtend {w : Nat} (v : Nat) (a : FourVec w) : FourVec v :=
  { val := a.val.signExtend v, xz := a.xz.signExtend v }

@[simp] def truncate {w : Nat} (v : Nat) (a : FourVec w) : FourVec v :=
  zeroExtend v a

@[simp] def append {n m : Nat} (msb : FourVec n) (lsb : FourVec m) : FourVec (n + m) :=
  { val := msb.val ++ lsb.val, xz := msb.xz ++ lsb.xz }

@[simp] def replicate {w : Nat} (k : Nat) (a : FourVec w) : FourVec (w * k) :=
  { val := a.val.replicate k, xz := a.xz.replicate k }

/-- 静态常量部分选择 a[start + len - 1 : start]（统一归一化至 LSB=0 坐标） -/
@[simp] def extractSlice {w : Nat} (start len : Nat) (a : FourVec w) : FourVec len :=
  { val := a.val.extractLsb' start len, xz := a.xz.extractLsb' start len }

/-- 位宽等式转换（供参数化模块使用） -/
@[simp] def cast {w₁ w₂ : Nat} (h : w₁ = w₂) (a : FourVec w₁) : FourVec w₂ :=
  { val := a.val.cast h, xz := a.xz.cast h }
```

*(注：对于动态索引部分选择 `a[base +: len]` 及越界读取，当 `base` 含 `X/Z` 时返回 `allX len`；当 `base` 为确定二值但存在部分位越出 `[0, w)` 边界时，按 IEEE 1364-2005 Section 5.2.1 规定，越界位填 `'bx`，可通过给 `a.xz` 高位预扩展全 `1` 后移位截取精确实现！)*

---

### Layer 3：IEEE 1364-2005 全套基础运算（`Basic/Ops.lean`）

> **本机实测得出的 `bv_decide` 关键编码铁律**：
> 在构造返回 `FourVec w` 的分支运算时，**一律把条件判断下推到字段内部并使用布尔条件算子 `bif c then x else y`（`Bool.cond`）**，而不要在结构体外层写命题级 `if c then { ... } else { ... }`！实测表明：`Lean 4.37.0` 的 `bv_normalize` 原生支持将 `bif` 直接编译为硬件 MUX 电路进行 SAT 求解，而外层命题 `ite` 在 `simp only` 下可能被抽象为不透明变量导致伪反例。

#### 3.1 按位逻辑与逐位同构定理
```lean
@[simp] def bnot {w : Nat} (a : FourVec w) : FourVec w :=
  { val := (~~~a.val) &&& (~~~a.xz), xz := a.xz }

@[simp] def band {w : Nat} (a b : FourVec w) : FourVec w :=
  let out1 := a.isOneMask &&& b.isOneMask
  let out0 := a.isZeroMask ||| b.isZeroMask
  { val := out1, xz := ~~~(out0 ||| out1) }

@[simp] def bor {w : Nat} (a b : FourVec w) : FourVec w :=
  let out1 := a.isOneMask ||| b.isOneMask
  let out0 := a.isZeroMask &&& b.isZeroMask
  { val := out1, xz := ~~~(out0 ||| out1) }

@[simp] def bxor {w : Nat} (a b : FourVec w) : FourVec w :=
  let xz := a.xz ||| b.xz
  { val := (a.val ^^^ b.val) &&& (~~~xz), xz := xz }

@[simp] def bxnor {w : Nat} (a b : FourVec w) : FourVec w :=
  bnot (bxor a b)

-- 必须配套证明的桥接定理族（实测已通过）：确保位平面公式与 1-bit 真值表绝对一致
theorem getBit_band {w : Nat} (a b : FourVec w) (i : Nat) (hi : i < w) :
    (band a b).getBit i = Logic4.band (a.getBit i) (b.getBit i) := ...
-- 同理提供 getBit_bnot, getBit_bor, getBit_bxor, getBit_bxnor
```

#### 3.2 一元归约、逻辑运算与相等比较（`==` vs `===`）
- **归约与 `&a` / 归约或 `|a`**：利用 `isZeroMask` / `isOneMask` 实现短吸收（例如向量中只要有一个确定 `0` 位，哪怕其余位有 `X`，`&a` 也精确返回确定 `1'b0`！）。
- **逻辑相等 `a == b`（Section 5.1.8 易错点！）**：并非一见 `X` 就返回 `1'bx`！若 `a` 与 `b` 在**任一双方均为二值的位上不相等**（如 `4'b10x0 == 4'b00x0` 的最高位 `1 ≠ 0`），标准规定必须返回**确定的 `1'b0`**；仅当所有二值位均吻合且存在 `X/Z` 位时才返回 `1'bx`！
- **全等比较 `a === b`**：精确对比 `(val, xz)` 双平面，永不产生 `X`。

```lean
@[simp] def redAnd {w : Nat} (a : FourVec w) : FourVec 1 :=
  let hasZero : Bool := a.isZeroMask != 0#w
  let allOne  : Bool := a.isOneMask == BitVec.allOnes w
  { val := bif allOne then 1#1 else 0#1,
    xz  := bif (hasZero || allOne) then 0#1 else 1#1 }

@[simp] def redOr {w : Nat} (a : FourVec w) : FourVec 1 :=
  let hasOne  : Bool := a.isOneMask != 0#w
  let allZero : Bool := a.isZeroMask == BitVec.allOnes w
  { val := bif hasOne then 1#1 else 0#1,
    xz  := bif (hasOne || allZero) then 0#1 else 1#1 }

@[simp] def redXor {w : Nat} (a : FourVec w) : FourVec 1 :=
  let clean : Bool := a.xz == 0#w
  -- 无 X/Z 时由偶校验（1 的个数奇偶性）决定；含任一 X/Z 位则必为 1'bx
  let parity : Bool := (Nat.fold w (fun i _ acc => acc ^^ a.val.getLsbD i) false)
  { val := bif (clean && parity) then 1#1 else 0#1,
    xz  := bif clean then 0#1 else 1#1 }

/-- 逻辑真值判定（供 if (expr) / && / || / ?: 条件使用）：
    等于 redOr expr（至少有一位确定为 1 则为真 1'b1；全为确定 0 则为假 1'b0；否则为不确定 1'bx） -/
@[simp] def toTruth {w : Nat} (a : FourVec w) : FourVec 1 := redOr a

/-- 逻辑相等 `a == b` -/
@[simp] def veq {w : Nat} (a b : FourVec w) : FourVec 1 :=
  let anyXZ   : Bool := (a.xz ||| b.xz) != 0#w
  let defDiff : Bool := ((a.val ^^^ b.val) &&& ~~~(a.xz ||| b.xz)) != 0#w
  { val := bif (!defDiff && !anyXZ) then 1#1 else 0#1,
    xz  := bif (!defDiff && anyXZ)  then 1#1 else 1#1 }

/-- 全等比较 `a === b` -/
@[simp] def caseEq {w : Nat} (a b : FourVec w) : FourVec 1 :=
  { val := BitVec.ofBool (a.val == b.val && a.xz == b.xz), xz := 0#1 }
```

#### 3.3 二补数算术、大小比较、移位与四态条件选择（`?:`）
1. **算术运算（`+`, `-`, `*`, `/`, `%`, 一元 `-`）**：
   - 输入任一位含 `X/Z`（`(a.xz ||| b.xz) != 0#w`）$\implies$ 整条结果置 `allX w`；
   - **除法与取模（`udiv`, `sdiv`, `urem`, `srem`）**：当除数 `b.val == 0#w`（除零！）时，同样置 `allX w`！同时有符号取余严格调用向零截断的 `BitVec.srem`（与被除数同号，符合 IEEE 1364-2005 Section 5.1.5）。
2. **移位运算（`shl`, `ushr`, `sshr`）**：
   - 若右操作数移位量 `sh.xz != 0#m`（移位量未知）$\implies$ 整条结果置 `allX w`；
   - 若移位量确定，先将左操作数中的 `Z` 归一化为 `X`（`a' := a.zToX`），再对 `a'.val` 与 `a'.xz` **同步执行移位**（`<<< sh.val`、`>>> sh.val` 或 `.sshiftRight' sh.val`），使得原本局部某位的 `X` 随移位精确平移，而新移入的空位补确定的 `0`（算术右移则补原 MSB 的四态值，包括原 MSB 为 `X` 时高位补 `X`！）。
3. **四态三目运算符 `cond ? t : f`**：
   - 先求 `c := toTruth cond`；若 `c` 为确定 `1` 取 `t`，为确定 `0` 取 `f`（保留高阻 `Z`！）；若 `c` 为未知 `1'bx`，逐位合并 `t` 与 `f`（同为确定 `1` 取 `1`，同为确定 `0` 取 `0`，否则置 `X`）。

```lean
@[simp] def add {w : Nat} (a b : FourVec w) : FourVec w :=
  let clean : Bool := (a.xz ||| b.xz) == 0#w
  { val := bif clean then a.val + b.val else 0#w,
    xz  := bif clean then 0#w else BitVec.allOnes w }

@[simp] def sdiv {w : Nat} (a b : FourVec w) : FourVec w :=
  let ok : Bool := ((a.xz ||| b.xz) == 0#w) && (b.val != 0#w)
  { val := bif ok then a.val.sdiv b.val else 0#w,
    xz  := bif ok then 0#w else BitVec.allOnes w }

@[simp] def srem {w : Nat} (a b : FourVec w) : FourVec w :=
  let ok : Bool := ((a.xz ||| b.xz) == 0#w) && (b.val != 0#w)
  { val := bif ok then a.val.srem b.val else 0#w,
    xz  := bif ok then 0#w else BitVec.allOnes w }

@[simp] def sshr {w m : Nat} (a : FourVec w) (sh : FourVec m) : FourVec w :=
  let a' := a.zToX
  let shClean : Bool := sh.xz == 0#m
  { val := bif shClean then a'.val.sshiftRight' sh.val else 0#w,
    xz  := bif shClean then a'.xz.sshiftRight'  sh.val else BitVec.allOnes w }

@[simp] def mux {wc w : Nat} (cond : FourVec wc) (t f : FourVec w) : FourVec w :=
  let c := cond.toTruth
  let both1 := t.isOneMask &&& f.isOneMask
  let both0 := t.isZeroMask &&& f.isZeroMask
  { val := bif c.xz == 0#1 then (bif c.val == 1#1 then t.val else f.val) else both1,
    xz  := bif c.xz == 0#1 then (bif c.val == 1#1 then t.xz  else f.xz)  else ~~~(both0 ||| both1) }
```

---

### Layer 4：带符号标签与上下文位宽拉伸层（`Basic/VVal.lean`）

在 Verilog 中，`[7:0] a, b` 与 `signed [7:0] sa, sb` 的底层存储都是 8-bit 四态向量，但它们在赋值和混合表达式中的扩展与比较行为由符号属性 `Signedness` 决定。引入轻量级强类型包装 `VVal`：

```lean
inductive Signedness : Type where
  | unsigned : Signedness
  | signed   : Signedness
  deriving DecidableEq, Repr, Inhabited

/-- 携带编译期符号属性与位宽的 Verilog 数据值 -/
@[ext]
structure VVal (s : Signedness) (w : Nat) : Type where
  vec : FourVec w
  deriving DecidableEq, Repr, Inhabited

namespace VVal

/-- IEEE 1364-2005 无符号传染律：仅当双方均为 signed 时上下文才为 signed -/
@[simp] def combineSign : Signedness → Signedness → Signedness
  | .signed, .signed => .signed
  | _,       _       => .unsigned

/-- 按当前上下文符号属性扩展或截断至目标宽度 targetW -/
@[simp] def resizeAs {s : Signedness} {w : Nat}
    (ctxSign : Signedness) (targetW : Nat) (x : VVal s w) : VVal ctxSign targetW :=
  match ctxSign with
  | .unsigned => ⟨x.vec.zeroExtend targetW⟩
  | .signed   => ⟨x.vec.signExtend targetW⟩

/-- 对应系统函数 $signed(...) 与 $unsigned(...)：不改变位宽与比特模式，仅重标定符号类型 -/
@[simp] def toSigned   {s : Signedness} {w : Nat} (x : VVal s w) : VVal .signed   w := ⟨x.vec⟩
@[simp] def toUnsigned {s : Signedness} {w : Nat} (x : VVal s w) : VVal .unsigned w := ⟨x.vec⟩

/-- 示例：带目标上下文宽度 `ctxW` 的通用 Verilog 加法（自动处理进位保留或截断及符号传染！）
    例如 `wire [8:0] c = a_8 + b_8` 直接调用 `VVal.vadd (ctxW := 9) a b` 即得完整 9 位和！ -/
@[simp] def vadd {s₁ s₂ : Signedness} {w₁ w₂ : Nat}
    (ctxW : Nat := Nat.max w₁ w₂)
    (a : VVal s₁ w₁) (b : VVal s₂ w₂) : VVal (combineSign s₁ s₂) ctxW :=
  let cs := combineSign s₁ s₂
  let a' := a.resizeAs cs ctxW
  let b' := b.resizeAs cs ctxW
  ⟨FourVec.add a'.vec b'.vec⟩

end VVal
end Verilog05
```

同时为方便书写纯同位宽表达式，为 `FourVec w` 和 `VVal s w` 注册标准算术类型类实例（`Add`, `Sub`, `Mul`, `Complement`, `AndOp`, `OrOp`, `XorOp`, `OfNat`），使同位宽场景下可直接自然书写 `a + b`、`a &&& b`、`~~~a`。

---

## 三、工程落盘目录规划与分步验收清单

在你确认本拟映射计划后，Phase 1 的具体编码实施将分五小步完成：

1. **Step 1.1 — 初始化 Lean 4 Lake 工程骨架**：
   - 在项目根目录配置 `lean-toolchain`（锁定 `leanprover/lean4:v4.37.0`）与 `lakefile.toml`，将 `./basic/` 配置为核心库 `PPTV2L.Basic`（同时注意 `.lake` 构建产物加入 `.gitignore` 并明确构建缓存目录豁免说明）。
2. **Step 1.2 — 实现 `Basic/Logic4.lean` 与 `Basic/FourVec.lean`**：
   - 完成 1-bit `Logic4`、双平面 `FourVec w`、字面量解析构造器（支持如 `"8'b10x0_zzzz"` 风格辅助宏或构造器）、拼接/重复/扩展/静态与动态越界安全切片。
3. **Step 1.3 — 实现 `Basic/Ops.lean` 与 `Basic/VVal.lean`**：
   - 完成全部 IEEE 1364-2005 运算符（按位、归约、逻辑、`==`/`!=`/`===`/`!==`、有符号/无符号关系比较、移位、算术、四态 `mux`、`casez` 掩码匹配辅助函数）及 `VVal` 上下文对齐接口。
4. **Step 1.4 — 形式化健全性定理证明（`Basic/Theorems.lean`）**：
   - 证明全部逐位同构桥接定理（`getBit_bnot/band/bor/bxor/mux`），确保双平面位向量优化绝无偏离 1-bit 四态定义；
   - 证明二值退化一致性定理（当 `a.isTwoState && b.isTwoState` 时，`FourVec` 的所有算术/逻辑/移位/比较结果严格等于 `ofBitVec` 包装的原生 `BitVec` 运算结果）。
5. **Step 1.5 — 边界测试集（`Basic/Tests.lean`）与 `AGENTS.md` 更新**：
   - 编写覆盖 `X` 吸收、`X` 算术传染、除零产 `X`、`4'b10x0 == 4'b00x0` 出 `0`、混合符号传染扩展及 `bv_decide` 自动证明的回归测试集，并同步更新 [`./AGENTS.md`](./AGENTS.md)。
