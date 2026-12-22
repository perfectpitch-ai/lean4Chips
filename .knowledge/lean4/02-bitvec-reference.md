# Lean 4 `Init.Data.BitVec` 完整精确规范手册

参考基准：**The Lean Language Reference (v4.37.0) — Section 21.5 Bitvectors**（`https://lean-lang.org/doc/reference/4.37.0/Basic-Types/Bitvectors/`）及标准库模块 `Init.Data.BitVec`。

> `BitVec` 已内置于 Lean 4 核心库 `Init` 中（无需额外安装第三方依赖即可使用基础运算；使用 `bv_decide` 仅需 `import Std.Tactic.BVDecide`）。

---

## 1. 底层逻辑模型与字面量语法

### 1.1 逻辑模型与运行时表示
- **定义**：`structure BitVec (w : Nat) : Type`，单个构造子 `BitVec.ofFin (toFin : Fin (2 ^ w))`。
- **零开销运行时**：由于 `BitVec w` 包装 `Fin (2 ^ w)`，而 `Fin` 包装 `Nat`，在内核规约与编译后原生代码中，`BitVec w` 直接复用 Lean 内核对高精度自然数 `Nat`（GMP / 小整数无装箱优化）的硬件级加速。
- **空位宽合法性**：`BitVec 0` 是合法的单元素类型（唯一值为 `0#0` / `BitVec.nil`）。
- **无符号与有符号视角**：`BitVec w` 本身**不携带符号类型标签**（与硬件物理寄存器一致！），无符号或二补数（Two's Complement）有符号解释完全取决于调用的运算符（例如 `ult` vs `slt`、`udiv` vs `sdiv`、`zeroExtend` vs `signExtend`）。

### 1.2 字面量语法
1. **固定位宽字面量 `num#width`（最常用，代码生成器首选）**：
   - `i#n` 是 `BitVec.ofNat n i` 的语法糖，值为 `i mod 2^n`（溢出自动截断高位）。
   - **严格词法要求**：**`#` 左右两侧严禁出现空格！**
     - 合法：`0#8`、`0xFF#8`、`0b1010_0101#8`、`5#(W + 1)`（右侧可以是带括号的任意 `Nat` 项，左侧必须是数字字面量；若左侧是表达式请直接调用 `BitVec.ofNat w expr` 或 `BitVec.ofInt w intExpr`）。
     - 非法：`5 # 8`、`5# 8`、`(3 + 2)#8`。
2. **上下文推断数字字面量**：当期望类型 `BitVec w` 已知时，可直接写 `0`、`255`、`0xff`（通过 `OfNat (BitVec w) n` 实例自动取模）。但在自动翻译器生成的代码中，**强烈建议始终显式写出 `val#width`**，杜绝类型推断歧义！
3. **无截断有界字面量 `num#'proof`**（需 `open BitVec`）：`BitVec.ofNatLT i proof`，要求提供 `i < 2 ^ w` 的证明以静态防止字面量意外截断。
4. **定理命名惯例**：在查阅标准库定理时，`0#n` 在定理名中拼作 `zero`（如 `BitVec.add_zero`），`1#n` 拼作 `one`。

---

## 2. 核心运算 API 精确签名与语义速查表

### 2.1 构造与类型转换
| 函数 / 记号 | 精确签名 | 语义说明 |
| :--- | :--- | :--- |
| `BitVec.zero n` / `0#n` | `(n : Nat) → BitVec n` | 全 `0` 向量 |
| `BitVec.allOnes n` | `(n : Nat) → BitVec n` | 全 `1` 向量（值 $2^n - 1$，二补数 `-1`） |
| `BitVec.fill w b` | `(w : Nat) → (b : Bool) → BitVec w` | 用 `w` 个布尔值 `b` 填充（如符号位广播 `BitVec.fill w x.msb`） |
| `BitVec.ofBool b` | `Bool → BitVec 1` | `false ↦ 0#1`, `true ↦ 1#1` |
| `BitVec.ofNat n i` | `(n i : Nat) → BitVec n` | `i mod 2^n` |
| `BitVec.ofInt n i` | `(n : Nat) → (i : Int) → BitVec n` | 整数转 `n` 位二补数 |
| `x.toNat` | `{w : Nat} → BitVec w → Nat` | 按无符号数转 `Nat`（范围 $[0, 2^w)$） |
| `x.toInt` | `{n : Nat} → BitVec n → Int` | 按二补数有符号数转 `Int`（范围 $[-2^{n-1}, 2^{n-1})$，当 $n=0$ 时为 `0`） |
| **`x.cast eq`** | `{n m : Nat} → (eq : n = m) → BitVec n → BitVec m` | **官方规范明确推荐**：位宽等式转换务必用 `x.cast eq` 而非 `eq ▸ x`，因为标准库为 `BitVec.cast` 配备了专用 `@[simp]` 消去引理！ |

### 2.2 位宽缩放、拼接、重复与位提取（Big-Endian 拼接约定）
| 函数 / 记号 | 精确签名 | 语义说明与边界行为 |
| :--- | :--- | :--- |
| **`x.zeroExtend v`**<br>（别名：`x.setWidth v`, `x.truncate v`） | `{w : Nat} → (v : Nat) → BitVec w → BitVec v` | **双向通用**：<br>• 若 `v > w`：高位补 `0`（零扩展）；<br>• 若 `v = w`：原样返回；<br>• 若 `v < w`：截断丢弃高位，保留低 `v` 位。 |
| **`x.signExtend v`** | `{w : Nat} → (v : Nat) → BitVec w → BitVec v` | **双向通用**：<br>• 若 `v > w`：高位补 `x.msb`（符号扩展；若 `w = 0` 补 `0`）；<br>• 若 `v ≤ w`：截断保留低 `v` 位。 |
| **`msbs ++ lsbs`**<br>（`BitVec.append`） | `{n m : Nat} → BitVec n → BitVec m → BitVec (n + m)` | **与 Verilog `{msbs, lsbs}` 完全同向**！左操作数处于高位（MSB 侧），右操作数处于低位（LSB 侧）。例：`0xAB#8 ++ 0xCD#8 = 0xABCD#16`。 |
| **`x.replicate i`** | `{w : Nat} → (i : Nat) → BitVec w → BitVec (w * i)` | 将 `x` 重复拼接 `i` 次，结果位宽为 `w * i`（注意不是 `i * w`，参数化证明时若需 `i * w` 需配合 `BitVec.cast (Nat.mul_comm w i)`）。 |
| **`x.extractLsb hi lo`** | `{n : Nat} → (hi lo : Nat) → BitVec n → BitVec (hi - lo + 1)` | 提取闭区间 `[hi : lo]`（假定 `hi ≥ lo`，越界高位隐式按 `0` 填充），返回宽度 `hi - lo + 1`。 |
| **`x.extractLsb' start len`** | `{n : Nat} → (start len : Nat) → BitVec n → BitVec len` | 从第 `start` 位（0 起算）起提取连续 `len` 位，**返回类型直接是干净的 `BitVec len`**（无自然数减法！强烈推荐翻译器优先使用 `extractLsb'` 以避免 `(hi - lo + 1)` 类型对齐烦恼！）。 |
| `x.getLsbD i` | `{w : Nat} → BitVec w → Nat → Bool` | 读取第 `i` 位（0 为最低位 LSB），若 `i ≥ w` 返回 `false`。亦可对 `i : Fin w` 使用 `x[i]`。 |
| `x.msb` | `{n : Nat} → BitVec n → Bool` | 返回最高有效位（符号位）；当 `n = 0` 时为 `false`。 |

### 2.3 按位运算与移位运算（极其关键的异构移位细节！）
| 函数 / 记号 | 精确签名 | 语义说明 |
| :--- | :--- | :--- |
| `x &&& y` | `BitVec n → BitVec n → BitVec n` | 按位与（`BitVec.and`） |
| `x \|\|\| y` | `BitVec n → BitVec n → BitVec n` | 按位或（`BitVec.or`） |
| `x ^^^ y` | `BitVec n → BitVec n → BitVec n` | 按位异或（`BitVec.xor`）；同或 XNOR 写作 `~~~(x ^^^ y)` |
| `~~~x` | `BitVec n → BitVec n` | 按位取反（`BitVec.not`） |
| **`x <<< y`** | `BitVec n → BitVec m → BitVec n`<br>或 `BitVec n → Nat → BitVec n` | 逻辑/算术左移，低位补 `0`。**原生支持异构位宽移位量 `y : BitVec m`**（当 `y.toNat ≥ n` 时结果为 `0#n`）！ |
| **`x >>> y`** | `BitVec n → BitVec m → BitVec n`<br>或 `BitVec n → Nat → BitVec n` | **逻辑右移**（`ushiftRight`），高位永远补 `0`。**原生支持异构位宽 `y : BitVec m`**！ |
| **`x.sshiftRight s`** | `{n : Nat} → BitVec n → Nat → BitVec n` | 算术右移（高位补 `x.msb`），**注意移位量参数 `s` 类型是 `Nat`**！ |
| **`x.sshiftRight' y`** | `{n m : Nat} → BitVec n → BitVec m → BitVec n` | 算术右移（高位补 `x.msb`），**移位量参数 `y` 类型是任意位宽 `BitVec m`**（等价于 `x.sshiftRight y.toNat`，且 `bv_decide` 原生支持对其做电路展开 Bit-blasting！**翻译非常量移位时务必用 `sshiftRight'`！**）。 |

### 2.4 算术与比较运算（重点关注除零与有符号取余差异！）
| 类别 | 函数 / 记号 | 精确语义与**关键边界警告** |
| :--- | :--- | :--- |
| 二补数公共算术 | `x + y`, `x - y`, `-x`, `x * y` | 模 $2^n$ 加、减、取负、乘（有符号与无符号位级行为完全一致）。 |
| 无符号除 / 模 | `x / y` (`BitVec.udiv`)<br>`x % y` (`BitVec.umod`) | **除零警告**：Lean 约定 **`x / 0#n = 0#n`** 且 **`x % 0#n = x`**！（另有 `BitVec.smtUDiv x 0#n = allOnes n`）。而 Verilog 除零产生全 `'bx`。 |
| 有符号除法 | **`x.sdiv y`** (`BitVec.sdiv`) | 向零截断（Truncating toward zero）的二补数有符号除法（与 Verilog 有符号 `/` 舍入方向一致！）。特殊边界：`x.sdiv 0#n = 0#n`；最小负数溢出 `(intMin n).sdiv (-1#n) = intMin n`。另有 `x.smtSDiv y` 遵循 SMT-LIB 除零约定。 |
| **有符号取余 vs 取模** | **`x.srem y`** vs `x.smod y` | **严禁混用**！<br>• **`x.srem y`**（向零截断余数，结果符号与**被除数 `x`** 相同，对应 SMT-LIB `bvsrem`）$\implies$ **精确对应 Verilog-2005 有符号 `%` 运算符**！<br>• `x.smod y`（向 $-\infty$ 向下取整模，结果符号与**除数 `y`** 相同，对应 SMT-LIB `bvsmod`）$\implies$ **不符合 Verilog `%` 语义**！ |
| 相等比较 | `x == y`, `x != y` (`Bool`)<br>`x = y`, `x ≠ y` (`Prop`) | 表达式求值中生成 `Bool`（再经 `BitVec.ofBool` 变 `BitVec 1`）；定理陈述中直接使用命题相等 `=`。 |
| 无符号大小比较 | `x.ult y`, `x.ule y` (`Bool`) | 分别对应无符号 `<` 和 `<=`（`>` 用 `y.ult x`，`>=` 用 `y.ule x`）。 |
| 有符号大小比较 | `x.slt y`, `x.sle y` (`Bool`) | 分别对应二补数有符号 `<` 和 `<=`（`>` 用 `y.slt x`，`>=` 用 `y.sle x`）。 |
