# Verilog-2005 → Lean 4 两遍式表达式推导与全运算符精确映射表

本文件是 `PPTV2L` 表达式翻译器的**核心实现规范**，将 [`../verilog/02-types-bitwidth-and-signedness.md`](../verilog/02-types-bitwidth-and-signedness.md) 的 IEEE 1364-2005 求值法则精确落地为 [`../lean4/02-bitvec-reference.md`](../lean4/02-bitvec-reference.md) 中的 Lean 4 `BitVec` 代码生成规则。

---

## 1. 两遍式类型、位宽与符号推导算法（Two-Pass Elaboration Algorithm）

严禁单遍（Single-pass）直接从 AST 输出 Lean 4 表达式！每个顶层表达式（如 `lhs = rhs` 的 `rhs`、或 `if (cond)` 的 `cond`）必须经过以下两遍标注：

### Pass 1：自底向上（Bottom-Up）计算固有属性 `(e.self_w : Nat, e.self_sign : Sign)`
```text
Sign ∈ { Signed, Unsigned }   where Signed ∧ Signed = Signed, otherwise Unsigned.

infer_self(e):
  match e:
  | Var(v)                 => (v.width, v.decl_sign)
  | BitSelect(v, idx)      => infer_independent(idx); return (1, Unsigned)           // 永远 Unsigned!
  | PartSelect(v, base, w) => infer_independent(base); return (w, Unsigned)          // 永远 Unsigned!
  | SizedLit(w, signed?, val) => (w, if signed? then Signed else Unsigned)
  | UnsizedDecLit(val)     => (32, Signed)                                           // 裸十进制如 `1` 为 32位 Signed!
  | UnsizedBasedLit(signed?, val) => (32, if signed? then Signed else Unsigned)      // `'d1` 无 s 为 32位 Unsigned!
  | SysSigned(arg)         => infer_independent(arg); return (arg.self_w, Signed)
  | SysUnsigned(arg)       => infer_independent(arg); return (arg.self_w, Unsigned)
  | Concat([e₁..eₖ])       => ∀i, infer_independent(eᵢ); return (∑ eᵢ.self_w, Unsigned)
  | Replicate(n, body)     => infer_independent(body); return (n * body.self_w, Unsigned)
  | UnaryRedOrLogNot(op, a)=> infer_independent(a); return (1, Unsigned)             // !, &, ~&, |, ~|, ^, ~^
  | BinaryLogical(op, a, b)=> infer_independent(a); infer_independent(b); return (1, Unsigned) // &&, ||
  | Compare(op, a, b)      => // <, <=, >, >=, ==, != (局部互为上下文，对外部封闭！)
      (wa, sa) := infer_self(a); (wb, sb) := infer_self(b)
      w_cmp := max(wa, wb); s_cmp := sa ∧ sb
      propagate_ctx(a, w_cmp, s_cmp); propagate_ctx(b, w_cmp, s_cmp)
      return (1, Unsigned)
  | Shift(op, a, shamt)    => // <<, >>, <<<, >>>
      (wa, sa) := infer_self(a)
      infer_independent(shamt) // shamt 严格自决定且按无符号解释！
      return (wa, sa)
  | UnaryArithBit(op, a)   => infer_self(a)                                          // +, -, ~
  | BinaryArithBit(op,a,b) =>
      (wa, sa) := infer_self(a); (wb, sb) := infer_self(b)
      return (max(wa, wb), sa ∧ sb)
  | Cond(c, t, f)          =>
      infer_independent(c)     // 条件 c 严格自决定！
      (wt, st) := infer_self(t); (wf, sf) := infer_self(f)
      return (max(wt, wf), st ∧ sf)

// 辅助过程：处理所有“自决定屏障”内部的子表达式
infer_independent(sub):
  (w, s) := infer_self(sub)
  propagate_ctx(sub, w, s)
```

### Pass 2：自顶向下（Top-Down）传播上下文位宽与符号 `propagate_ctx(e, ctx_w, ctx_sign)`
- **对于赋值语句 `lhs = rhs`（或端口连接）**：
  1. 先对 `rhs` 运行 `(rw, rs) := infer_self(rhs)`；
  2. 计算上下文位宽 `W_ctx := max(lhs.width, rw)`；
  3. **关键规则（IEEE 1364-2005 Sec 5.5.3）**：上下文符号性**仅取 `rs`（忽略 `lhs.decl_sign`！）**，调用 `propagate_ctx(rhs, W_ctx, rs)`；
  4. 生成 `rhs` 在 `W_ctx` 位下的 Lean 4 `BitVec W_ctx` 项 `rhs_code`，最后若 `W_ctx != lhs.width`（即 `rw > lhs.width`），在顶层包一层截断 `rhs_code.setWidth lhs.width`！

```text
propagate_ctx(e, ctx_w, ctx_sign):
  e.eval_w := ctx_w; e.eval_sign := ctx_sign
  match e:
  | UnaryArithBit(_, a)     => propagate_ctx(a, ctx_w, ctx_sign)
  | BinaryArithBit(_, a, b) => propagate_ctx(a, ctx_w, ctx_sign); propagate_ctx(b, ctx_w, ctx_sign)
  | Shift(_, a, _)          => propagate_ctx(a, ctx_w, ctx_sign) // 仅左操作数继承外层上下文！
  | Cond(_, t, f)           => propagate_ctx(t, ctx_w, ctx_sign); propagate_ctx(f, ctx_w, ctx_sign)
  | Leaf / Barrier 节点     =>
      // (包括 Var, Lit, BitSelect, PartSelect, Concat, Replicate, SysSigned, SysUnsigned, Compare, Logical, Reduction)
      // 它们内部已在 infer_independent / Compare 中固化了自身求值宽度 e.self_w，
      // 只需在叶节点出口处从 e.self_w 扩展到外层要求的 ctx_w：
      //   注意扩展方式取决于该节点【自身的 e.self_sign 与外层 ctx_sign 的协同】：
      //   在 IEEE 1364-2005 中，若 ctx_sign == Signed（意味着该上下文树所有叶节点本身都是 Signed），执行 `.signExtend ctx_w`；
      //   若 ctx_sign == Unsigned，一律执行 `.zeroExtend ctx_w`！
```

> **验证该两遍式算法的经典试金石用例**：
> `wire signed [7:0] a = -8'sd4; wire [15:0] y = (a >>> 1) + 8'd0;`
> - Pass 1：`a` 为 `(8, Signed)` $\implies$ `a >>> 1` 为 `(8, Signed)`；`8'd0` 为 `(8, Unsigned)` $\implies$ 根 `+` 为 `(8, Signed ∧ Unsigned = Unsigned)`！
> - Pass 2：`W_ctx = max(16, 8) = 16`，`ctx_sign = Unsigned` 向下传入 `+`，再传入 `a >>> 1` 及其左操作数 `a`！
> - 结果：`a` 被**零扩展**为 `16` 位 `0x00FC#16`，`>>>` 因 `eval_sign == Unsigned` 退化为**逻辑右移**得到 `0x007E#16`，加 `0#16` 得 `0x007E#16`——与商业综合器及标准 Verilog 仿真器 100% 比特级吻合！

---

## 2. 全运算符精确翻译对照表（已对齐至目标宽度 `W` 后的节点发射规则）

在下表中，设经过两遍式标注与叶节点扩展后，参与运算的操作数已经具有目标位宽 `W`（即 `x, y : BitVec W`），当前节点的求值符号属性为 `S ∈ {Signed, Unsigned}`：

### 2.1 算术与按位运算（输入 `BitVec W` → 输出 `BitVec W`）
| Verilog-2005 运算符 | `S == Unsigned` 时的 Lean 4 表达 | `S == Signed` 时的 Lean 4 表达 | 健全性与语义备注 |
| :--- | :--- | :--- | :--- |
| `+x` | `x` | `x` | 一元正号（但注意 `+x` 参与上下文位宽拉伸） |
| `-x` | `-x` | `-x` | 二补数取负（模 $2^W$） |
| `x + y` | `x + y` | `x + y` | 模 $2^W$ 加法 |
| `x - y` | `x - y` | `x - y` | 模 $2^W$ 减法 |
| `x * y` | `x * y` | `x * y` | 模 $2^W$ 乘法（因操作数已在乘法前扩展到 `W` 位，高位积与真实硬件一致！） |
| **`x / y`** | `x / y` (`BitVec.udiv`) | **`x.sdiv y`** | **必须记录侧条件 `y ≠ 0#W`**！（见第 3 节） |
| **`x % y`** | `x % y` (`BitVec.umod`) | **`x.srem y`** | **必须用 `srem`（向零截断余数），严禁用 `smod`！同时记录侧条件 `y ≠ 0#W`**！ |
| `~x` | `~~~x` | `~~~x` | 按位取反 |
| `x & y` | `x &&& y` | `x &&& y` | 按位与 |
| `x \| y` | `x \|\|\| y` | `x \|\|\| y` | 按位或 |
| `x ^ y` | `x ^^^ y` | `x ^^^ y` | 按位异或 |
| `x ~^ y` 或 `x ^~ y` | `~~~(x ^^^ y)` | `~~~(x ^^^ y)` | 按位同或（XNOR） |

### 2.2 移位运算（左操作数 `x : BitVec W`，右操作数 `sh : BitVec W_sh` 自决定无符号）
| Verilog-2005 运算符 | `S == Unsigned` 时的 Lean 4 表达 | `S == Signed` 时的 Lean 4 表达 | 备注 |
| :--- | :--- | :--- | :--- |
| `x << sh` | `x <<< sh` | `x <<< sh` | Lean 4 `<<<` 原生支持异构位宽 `sh : BitVec W_sh`！ |
| `x <<< sh` | `x <<< sh` | `x <<< sh` | 算术左移与逻辑左移完全等价（低位补 `0`）。 |
| `x >> sh` | `x >>> sh` | **`x >>> sh`** | **注意**：哪怕 `S == Signed`，普通 `>>` 在移位阶段也永远高位补 `0`（逻辑右移）！ |
| **`x >>> sh`** | **`x >>> sh`** | **`x.sshiftRight' sh`** | **核心区别**：仅当 `S == Signed` 时才调用异构算术右移 `x.sshiftRight' sh`；若 `S == Unsigned` 则退化为 `x >>> sh`！ |

### 2.3 关系与相等比较（局部对齐后 `x, y : BitVec W_cmp` → 输出 `BitVec 1`）
| Verilog-2005 运算符 | `S_cmp == Unsigned` 时的 Lean 4 表达 | `S_cmp == Signed` 时的 Lean 4 表达 |
| :--- | :--- | :--- |
| `x == y` | `BitVec.ofBool (x == y)` | `BitVec.ofBool (x == y)` |
| `x != y` | `BitVec.ofBool (x != y)` | `BitVec.ofBool (x != y)` |
| `x < y` | `BitVec.ofBool (x.ult y)` | `BitVec.ofBool (x.slt y)` |
| `x <= y` | `BitVec.ofBool (x.ule y)` | `BitVec.ofBool (x.sle y)` |
| `x > y` | `BitVec.ofBool (y.ult x)` | `BitVec.ofBool (y.slt x)` |
| `x >= y` | `BitVec.ofBool (y.ule x)` | `BitVec.ofBool (y.sle x)` |

### 2.4 一元归约（Reduction）与逻辑运算（输入自决定 `a : BitVec Wa, b : BitVec Wb` → 输出 `BitVec 1`）
无需按位循环展开！利用代数等价式生成的 Lean 4 代码既简洁又对 `bv_decide` / `simp` 最友好：

| Verilog-2005 运算符 | 最优代数等价 Lean 4 表达（输出 `BitVec 1`） | 等价性依据 |
| :--- | :--- | :--- |
| `&a`（归约与） | `BitVec.ofBool (a == BitVec.allOnes Wa)` | 所有位均为 1 $\iff a = 2^{W_a}-1$ |
| `~&a`（归约与非） | `BitVec.ofBool (a != BitVec.allOnes Wa)` | `&a` 取反 |
| `\|a`（归约或） | `BitVec.ofBool (a != 0#Wa)` | 至少有一位为 1 $\iff a \neq 0$ |
| `~\|a`（归约或非） | `BitVec.ofBool (a == 0#Wa)` | 所有位均为 0 $\iff a = 0$ |
| `^a`（归约异或 / 奇偶校验） | `(Nat.fold Wa (fun i _ acc => acc ^^^ a.getLsbD i) false |> BitVec.ofBool)`（具体小位宽也可折叠为异或树或 `(a.extractLsb' 0 1) ^^^ ...`） | 仅异或归约无常数级算术简写；具体位宽下直接发射平衡异或树或基于 `popcount` 最低位对 `bv_decide` 极快！ |
| `~^a` 或 `^~a`（归约同或） | 对 `^a` 的 `Bool` 取 `!` 后再 `BitVec.ofBool` | 偶校验 |
| `!a`（逻辑非） | `BitVec.ofBool (a == 0#Wa)` | 真值判断为 `a != 0` 的否定 |
| `a && b`（逻辑与） | `BitVec.ofBool ((a != 0#Wa) && (b != 0#Wb))` | 双侧各自先转 `Bool` |
| `a \|\| b`（逻辑或） | `BitVec.ofBool ((a != 0#Wa) \|\| (b != 0#Wb))` | 双侧各自先转 `Bool` |
| `c ? t : f`（条件选择） | `if c != 0#Wc then t else f` | `c : BitVec Wc` 自决定，`t, f : BitVec W` 已对齐 |

### 2.5 拼接、重复与位切片（已归一化为 `[N-1 : 0]`，LSB=0 索引）
- **拼接 `{e1, e2, ..., ek}`**：`e1 ++ e2 ++ ... ++ ek`（注意 Lean 4 中 `++` 右结合，类型 `BitVec (w1 + (w2 + w3))` 与左结合 `BitVec ((w1 + w2) + w3)` 在参数化位宽下相差 `Nat.add_assoc`，具体常数位宽下由内核自动计算合一为具体数字如 `BitVec 24`，零开销！参数化模式下统一最后 `.cast (by omega)` 到目标位宽）。
- **重复 `{N{e}}`**：
  - 若 `e` 为编译期常量（如 `{8{1'b0}}` 或 `{{7{1'b0}}, 1'b1}`），直接在 Elaboration 期折叠为定宽字面量 `0#8`、`1#8`；
  - 若 `e` 为动态信号且具体重复次数 `N` 较小，直接发射拼接链 `e ++ e ++ ... ++ e`（最利于 `bv_decide` 零预处理直接做 Bit-blasting，因为 `bv_normalize` 默认仅内置 `BitVec.replicate_zero`，未内置 `replicate_succ`）；
  - 参数化场景或大次数重复使用 `(e.replicate N)`（证明时配合 `simp [BitVec.replicate_succ, BitVec.replicate_zero]` 展开）。
- **常量切片 `v[hi : lo]`**：`v.extractLsb' lo (hi - lo + 1)`（优先用 `extractLsb' start len`！）。
- **单比特读取 `v[idx]`**（`idx : BitVec W_idx`）：
  - 当 `idx` 为常量 `k`：`v.extractLsb' k 1`；
  - 当 `idx` 为动态变量：`BitVec.ofBool (v.getLsbD idx.toNat)`（同时注意越界语义，见第 3 节）。
- **动态部分选择 `v[base +: W]`**：`v.extractLsb' base.toNat W`（对 `bv_decide` 友好写法：`((v >>> base).setWidth W)`！注意：**`(v >>> base).setWidth W` 完全避免了 `.toNat` 转换，100% 停留在纯 `BitVec` 算子内，`bv_decide` 可直接对其做原生移位电路 Bit-blasting**！且只要不越界，`((v >>> base).setWidth W) = v.extractLsb' base.toNat W` 恒成立！）。
- **动态部分选择 `v[base -: W]`**（在 `[N-1:0]` 下且 `base ≥ W - 1`）：当不越界时等价于 `((v >>> (base - (W - 1)#W_base)).setWidth W)`（注意需检查 `base.toNat ≥ W - 1` 防止无符号下溢回绕！若 `base` 位宽较窄可能存在边界情况，可先将 `base` 零扩展至足够宽度后与 `(W - 1)` 比较）。

---

## 3. 未定义行为（`'bx` 源）的形式化健全性侧条件（Side-Conditions）生成规范

为了杜绝“在二值 `BitVec` 模型中利用 `x / 0 = 0` 或越界读得 `0` 证伪为真”的健全性漏洞，翻译器在扫描每个表达式时同时累积一个布尔安全卫士列表 `guards : List Bool`（仅在该表达式所在控制流分支被激活时才需满足！即在 `if c then e1 else e2` 中，`e1` 的卫士受 `c` 前提保护 `(!c) || guard_e1`）：

1. **除法 / 取模非零卫士**：遇到 `x / y` 或 `x % y`，生成卫士 `y != 0#W`。
2. **动态索引不越界卫士**：遇到长度为 $N$ 的向量/数组的动态访问 `v[idx]` 或 `v[base +: W]`（当 $N$ 不是 $2^{W_{idx}}$ 的整幂或 `base + W > N` 可能越界时），生成卫士 `idx.toNat < N`（位向量形式：`(idx.zeroExtend W_safe).ult (BitVec.ofNat W_safe N)`）。
3. **显式 `'bx` 赋值不可达卫士**（或自由符号见证输入）：若某分支含 `out = 8'bx`，要么在 `Inputs` 中增补一个未约束符号输入 `«__x_witness_k» : BitVec 8` 替代该字面量（**最推荐**：完全忠实于综合器可任选 0/1 的语义，无需额外旁条件即可直接交给 `bv_decide` 全称验证！），要么记录该分支不可被有效输出采样的卫士。

模块最终自动导出：
```lean
@[simp]
def stepSafe (s : State) (inp : Inputs) : Bool :=
  guard₁ && guard₂ && ...
```
在主安全定理中同时验证 `Inv s → stepSafe s inp = true`，即可同时证明电路**逻辑正确**且**在所有可达状态下绝不触发硬件未定义 `'bx` 行为**！
