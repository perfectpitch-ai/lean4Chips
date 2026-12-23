# `v05_decide` 自动化证明策略原理、兼容性铁律与验证模板

---

## 1. `v05_decide` 策略用法与工作原理

定义于 [`../../basic/Verilog05/Tactic.lean`](../../basic/Verilog05/Tactic.lean)，支持两种调用形式：
- `v05_decide`：当模块定义已展开或目标仅涉及 `Verilog05` 原语时直接闭合目标；
- `v05_decide [my_mod, helper_def, ...]`：**推荐标准写法**，在受保护的 `simp` 上下文中安全展开模块定义并一步完成 SAT 证明。

内部执行流水线：
1. 利用 `VVal.ext_iff`、`FourVec.ext_iff`、`Prod.mk.injEq` 将所有四态值等式拆解为底层 `(val : BitVec w)` 与 `(xz : BitVec w)` 双位平面等式；
2. 运行受控 `simp`（展开 `@[simp]` 四态算子与 `BitVec.allOnes`，**同时显式屏蔽 `-BitVec.ushiftRight_eq', -BitVec.shiftLeft_eq', -BitVec.sshiftRight_eq'`**）；
3. 执行 `try subst_vars` 将诸如 `h_x2 : ax = 0#32`（二值假设 `isTwoState = true` 化简所得）自动代入目标，消去四态不确定分支；
4. 再次拆解残余结构体等式并化简后，调用 `rfl` / `decide` / `bv_decide`（经 Lean 内核证书校验的位爆破 SAT 求解器）自动完成证明。

---

## 2. Lean 4.37.0 下保障 `bv_decide` 100% 畅通的五条底层工程铁律

在扩展 `Verilog05` 底座或编写新翻译生成规则时，必须严格遵守以下五条已在实战中验证的铁律：

1. **严禁对含符号移位或 `+:`/`-:` 切片的模块先运行无限制 `dsimp [mod] at *`！**
   - **原因**：Lean 4 标准库中异构移位实例 `HShiftRight (BitVec n) (BitVec m)` 的定义体是 `fun x y => x >>> y.toNat`。无限制 `dsimp` 会直接将其按定义展开为 `.toNat`（跨越到 `Nat` 域），导致 `bv_decide` 无法对桶形移位器进行位爆破！
   - **正解**：直接调用 `v05_decide [mod]`（其内部通过 `-BitVec.ushiftRight_eq'` 等屏蔽了向 `.toNat` 的改写，使符号移位保留在原生 `BitVec` 域内）。
2. **携带算术位宽表达式（如 `n + m`）的类型类 `@[simp]` 引理必须加 `no_index`**：
   - **原因**：Lean 4 的 `simp` 判别树（`DiscrTree`）按语法头符号索引类型参数；若引理写作 `@HAppend.hAppend ... (VVal .unsigned (n + m))`，则无法匹配期望类型已归约为字面量 `VVal .unsigned 12` 的目标项。
   - **正解**：使用 `(VVal .unsigned (no_index (n + m)))`（参见 `FourVec.append_eq` 与 `VVal.append_eq`）。
3. **位宽最大值禁止使用 `Nat.max` / `max`**：
   - **原因**：`1#(max 4 4)` 不会在默认 `simp` 中归约为 `1#4`，会阻塞 `bv_decide`。
   - **正解**：统一使用 `@[simp] def FourVec.maxW (a b : Nat) := if a ≤ b then b else a`。
4. **条件分支下沉至 `BitVec` 字段内的 `bif`（`Bool.cond`）**：
   - **原因**：包裹在整个 `FourVec`/`VVal` 结构体外层的命题 `if p then s1 else s2`（`ite`）在未完全拆解时会被 `bv_decide` 抽象为不透明变量。
   - **正解**：使用 `MuxMergeable.bmux` / `FourVec.mux` 将条件推入 `val` 与 `xz` 字段内部。
5. **`rcases` 解构带假设的 `VVal` 变量前先 `revert` 相关假设**：
   - **原因**：若上下文已有 `hx : x.isTwoState = true`，直接 `rcases x with ⟨⟨xv, xx⟩⟩` 可能不会同步改写旧假设中的 `x`。
   - **正解**：`revert hx; rcases x with ⟨⟨xv, xx⟩⟩; intro hx; v05_decide [mod]`。

---

## 3. 三类典型硬件形式化验证模板

### 模板 A：单拍组合逻辑 / 单步状态转移完备性证明（固定位宽全输入覆盖）
```lean
theorem alu_spec (s : MyState) (inp : MyIn)
    (ha : inp.a.isTwoState = true) (hb : inp.b.isTwoState = true) :
    (my_mod.out s inp).y.valOf = inp.a.valOf + inp.b.valOf := by
  rcases s with ⟨...⟩
  revert ha hb
  rcases inp with ⟨⟨⟨av, ax⟩⟩, ⟨⟨bv, bx⟩⟩⟩
  intro ha hb
  v05_decide [my_mod]
```

### 模板 B：多拍流水线 / 跨周期协议事务端到端证明（如 `ServAligner`、`AxisCrosspoint`、`UartTx`/`UartRx`）
直接利用 `let (s1, o1) := m.eval s0 inp0`、`let (s2, o2) := m.eval s1 inp1` 串联展开 $K$ 拍状态演化，对任意符号化输入数据包与路由选择字调用 `v05_decide [m]` 一键证明跨周期重组或路由等价性。

### 模板 C：无限时钟周期全局安全不变式归纳证明（`VModule.invariant` / `always_posedge_invariant`）
对于任意周期 $t \ge t_0$ 的全局安全性质，调用 `VModule.invariant`（状态机层）或 `always_posedge_invariant`（`Module` 信号层），将无限时域验证归约为 `h_base`（复位后初始态满足 `Inv`）与 `h_step`（单拍演化保持 `Inv` 并推出 `Post`），其中 `h_base` 与 `h_step` 各自均可由 `v05_decide` 闭合！

### 模板 D：自顶向下 `Module InPorts OutPorts` 任意周期 $t$ 黑盒端口时序定理与黄金模型全周期等价证明
1. **任意周期 $t : \text{Nat}$ 黑盒端口时序性质**（不暴露内部寄存器）：
   - 对单拍或短流水线（如 `SyncReset`、`ServAligner`、`AxisCrosspoint`），直接对 `(my_mod inp).out_port (t + k)` 用 `simp only [Module.instantiate, my_mod, assign, always_posedge, VVal.assignTo_self]` 展开 $k$ 拍，泛化第 $t$ 拍信号值后调用 `v05_decide`。
   - 对含大型 `MuxMergeable` 寄存器组（如 9 寄存器 `UartRxState`）的多拍时序（$t \to t+3$），采用**逐拍快照折叠**（依次 `have h1 : regs (t + 1) = ...`、`have h2 : regs (t + 2) = ...`），让第 $t$ 拍复位收敛后的常量立即化简，避免 3 层符号化 `MuxMergeable` 树爆炸。
2. **与 `GoldenCases` 状态机模型的无限时域（$\forall t : \text{Nat}$）强等价证明**：
   - 先对 `t` 做数学归纳法（`induction t with | zero => rfl | succ n ih => ...`），证明内部 `always_posedge (fooSeqNext inp) init t` 与 `(GoldenCases.foo.stateStream gInp t)` 在任意周期逐寄存器相等；
   - 再重写 `rw [h_st t]` 并 `simp only [assign, VVal.assignTo_self]`（利用 `@[simp] theorem VVal.assignTo_self` 自动消去同宽 `assign` 的冗余恒等扩展），即可证得所有输出 `wire`/`reg` 在 $\forall t : \text{Nat}$ 上完全一致。
