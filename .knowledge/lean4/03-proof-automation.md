# Lean 4 硬件形式化验证证明自动化武器库

参考基准：**The Lean Language Reference (v4.37.0)** — Section 14 (`Tactic Proofs`), Section 15 (`The Simplifier`), Section 16 (`The grind tactic`), Section 21.5.4 (`Bitvectors - Automation`).

将芯片 RTL 翻译为 Lean 4 的最终目的是高效完成**等价性验证（LEC / Refinement）**、**安全不变量证明（Safety Invariants）**与**功能正确性验证**。翻译器生成的代码风格直接决定了下游 Tactic 能否一键自动闭合证明目标！

---

## 1. 三大主力自动化 Tactic 的分工矩阵

| Tactic | 引入模块 | 核心求解引擎与机制 | 最擅长的硬件验证场景 | 明确的局限与禁区 |
| :--- | :--- | :--- | :--- | :--- |
| **`bv_decide`** | `import Std.Tactic.BVDecide` | **SAT Bit-Blasting + 证书校验**：将有限位宽 `BitVec` 与 `Bool` 命题展平为 AIG 电路与 CNF，调用高性能外部 SAT 求解器（CaDiCaL），再由 Lean 编写并经形式化证明健全的原生证书检查器核验 LRAT 不可满足证书。 | **具体固定位宽**（如 8/16/32/64 位）的组合逻辑等价性、复杂位操作/算术恒等式、ALU 单步正确性、有限拍数展开（BMC）与单步归纳不变式检查（Inductive Step）。 | 1. **不支持未实例化的符号位宽参数 `(W : Nat)`**（必须位宽具体化才能 Bit-blast）；<br>2. 大位宽乘法器/除法器（如 64位×64位）可能导致 SAT 搜索超时；<br>3. 依赖原生归约公理 `Lean.ofReduceBool`（外部求解器本身不在可信基 TCB 内）。 |
| **`grind`** | 核心内置（无需额外导入） | **SMT 风格多引擎协同白板**：在 Lean 内核内部协同运行等式闭包（Congruence Closure）、E-matching、线性整数算术（LIA）、交换环代数与受控分情况讨论，生成**纯内核证明项**。 | 架构级数据通路推理、将大型算术/乘法器视作未解释函数（Uninterpreted Functions）、存储器数组读写公理（Read-over-Write）、多模块状态机胶水逻辑与控制流分支消解。 | 不擅长需要成千上万次布尔位级搜索的纯位向量组合爆炸问题（官方手册明确指出此类位级目标应交给 `bv_decide`）。 |
| **`simp` + `omega`** | 核心内置 | 重写规约（`@[simp]` 引理集）+ Presburger 线性自然数/整数算术决策过程（`omega`）。 | 1. 展开状态转移定义 `step` / `comb`；<br>2. **参数化位宽 `(W : Nat)` 证明**：自动消解 `BitVec.cast` 中的位宽线性等式（如 `(W - 1) + 1 = W` 当 `W > 0`）。 | `omega` 只懂 `Nat` / `Int` 线性算术，不懂按位与或异或；需先通过 `BitVec.toNat` 引理桥接。 |

---

## 2. 为了让 `bv_decide` 与 `grind` 跑得最快，翻译器代码生成的黄金准则

翻译器在生成 Lean 4 代码时，遵循以下四条准则可让自动化证明成功率提升一个数量级：

1. **组合与单步转移函数标记 `@[simp]`（或提供专门的 `@[simp]` 展开定理集）**：
   - `bv_decide` 在做 Bit-blasting 前需要先看清 `BitVec` 和 `Bool` 的基本运算表达式。若状态封装在自定义 `structure State` 和辅助函数 `comb` / `step` 中，通常证明脚本只需两步：
     ```lean
     simp only [Module.step, Module.comb] -- 展开结构体投影与辅助绑定
     bv_decide                            -- 一键完成全部位级推理
     ```
2. **优先使用 `Bool` 与 `BitVec` 原生运算，避免在数据通路中无故绕道 `Nat` / `Int`**：
   - **反面教材**：把 `a + b` 翻译成 `BitVec.ofNat 8 (a.toNat + b.toNat)`——这会打断 `bv_decide` 的电路结构识别！
   - **正确做法**：始终使用 `BitVec` 原生算子（`+`, `-`, `*`, `&&&`, `|||`, `^^^`, `~~~`, `<<<`, `>>>`, `sshiftRight'`, `zeroExtend`, `signExtend`, `extractLsb'`, `++`, `ult`, `slt`, `==`）。
3. **控制流优先在 `BitVec` 字段级生成 `bif cond then t else e`（即 `Bool.cond`，其中 `cond : Bool`）**：
   - **实测重要细节（Lean 4.37.0）**：`bv_normalize` 原生支持将布尔条件算子 `bif c then bv1 else bv2` 直接编译为硬件 MUX 电路；而若在自定义结构体外层写命题级 `if c then s1 else s2`（`ite`），仅做 `simp only [...]` 时可能残留未被反射的 `ite` 项导致 `bv_decide` 将其抽象为不透明变量。
   - 因此在构造复合状态或双平面四态向量时，应将 `bif` 下推至 `BitVec` 字段内部（如 `{ val := bif c then ..., xz := bif c then ... }`），证明时配合 `ext1 <;> simp only [...] <;> bv_decide` 即可稳定一键闭合。
   - 当 Verilog 条件表达式为多位向量 `if (vec)` 时，先归约为 `Bool`（二值下 `vec != 0#W`，四态下 `toTruth vec`）再送入 `bif`。
4. **保持 SSA `let` 共享结构，禁止在代码生成期暴力内联指数膨胀的 DAG**：
   - 芯片电路中常见多级共享信号（如进位链、多路选择树中间节点）。若翻译器将每个引用处都复制展开成树，会导致生成的 `.lean` 文件体积指数级爆炸！
   - **正确做法**：在 Lean 4 函数体中按拓扑序输出 `let wire_a : BitVec 8 := ...`，保留 DAG 共享结构；Lean 内核与 `bv_decide` 的 AIG 构造器都能够高效利用共享子项。

---

## 3. 时序电路（Sequential RTL）形式化验证的标准证明模式

对于翻译器生成的同步状态机 `step : State → Inputs → State` 与 `outputs : State → Inputs → Outputs`，后续验证智能体通常采用以下三种标准证明骨架：

### 模式 A：组合电路 / 单周期等价性验证（Combinational Equivalence）
```lean
theorem alu_equiv_spec (inp : Alu.Inputs) :
    (Alu.comb inp).result = aluSpec inp.op inp.a inp.b := by
  cases inp
  simp only [Alu.comb, aluSpec]
  bv_decide
```

### 模式 B：归纳不变式验证（k-Induction / Inductive Invariant）
证明某个安全属性 `Inv : State → Prop` 在所有可达状态上恒成立：
1. **复位基例（Base Case）**：证明芯片经复位信号作用后的状态满足不变式：
   `theorem inv_after_reset (s : State) (inp : Inputs) (hrst : inp.rst_n = false) : Inv (step s inp)`
2. **归纳保持步（Inductive Step）**：证明在正常工作周期下不变式保持：
   `theorem inv_preserved (s : State) (inp : Inputs) (hinv : Inv s) (hrst : inp.rst_n = true) : Inv (step s inp)`
   （当 `State` 各字段拆开后，对固定位宽设计，`rcases s with ⟨...⟩; rcases inp with ⟨...⟩; simp [Inv, step] at *; bv_decide` 往往能全自动证完归纳步！）

### 模式 C：流水线 / 微架构精化证明（Burch-Dill Flushing / Simulation Relation）
定义抽象规范机 `SpecState`、实现电路 `ImplState` 与抽象映射/精化关系 `R : ImplState → SpecState → Prop`，利用 `grind` + `simp` + 局部数据通路 `bv_decide` 引理分层完成流片级模块验证。
