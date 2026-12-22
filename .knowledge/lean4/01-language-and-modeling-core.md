# Lean 4 版本锁定机制与面向硬件建模的核心语言机制

参考基准：
- **The Lean Language Reference（稳定版 `4.37.0` 基准）**：https://lean-lang.org/doc/reference/4.37.0/ （滚动最新版：https://lean-lang.org/doc/reference/latest/ ）
- **Theorem Proving in Lean 4 (TPIL4)**：https://leanprover.github.io/theorem_proving_in_lean4/
- **Functional Programming in Lean (FPIL)**：https://lean-lang.org/functional_programming_in_lean/

---

## 1. 版本锁定（`lean-toolchain`）与跨版本精确核查规程

Lean 4 处于高速演进期（约每月发布一个稳定版本，如 `v4.36.0`、`v4.37.0`），不同版本间标准库定理命名或 Tactic 选项可能发生微调。所有生成 Lean 4 代码或编写证明的智能体必须遵守以下规程：

1. **以工程根目录的 `lean-toolchain` 文件为唯一版本真值**：
   - 标准内容格式为单行：`leanprover/lean4:v4.37.0`（通过 `elan` 自动拉取并隔离编译器与 `Init`/`Std` 标准库）。
   - 构建系统统一使用 **Lake**（配置文件为 `lakefile.toml` 或 `lakefile.lean`）。
2. **如何精确查阅任意指定版本 `X.Y.Z` 的规范与 API**：
   - **语言规范手册**：访问 `https://lean-lang.org/doc/reference/<X.Y.Z>/`（注意 URL 中版本号**不带 `v`**，如 `https://lean-lang.org/doc/reference/4.37.0/`），并查阅 `releases/` 了解版本差异。
   - **标准库源码级精确签名**：访问 `https://github.com/leanprover/lean4/tree/v<X.Y.Z>/src/Init/Data/BitVec`（Tag 带 `v`）；若本地已安装 `lean`，最可靠的校验手段是在临时文件中运行 `lake env lean` 并执行 `#check BitVec.<fn>`。

---

## 2. 面向 RTL 电路翻译的 Lean 4 核心类型与语法结构

### 2.1 `structure`（积类型 / 命名记录）—— 端口束与寄存器状态的首选载体
Verilog 模块包含大量输入端口、输出端口和内部状态寄存器。在 Lean 4 中应优先使用 `structure` 而非匿名元组 `×`：

```lean
structure CounterInputs (W : Nat) where
  rst_n : Bool        -- 或 BitVec 1（见 mapping/01 约定）
  en    : Bool
  load  : Bool
  din   : BitVec W
  deriving DecidableEq, Repr, Inhabited

structure CounterState (W : Nat) where
  cnt   : BitVec W
  deriving DecidableEq, Repr, Inhabited
```

**工程优势**：
- **纯函数式记录更新语法 `{ s with cnt := next_cnt }`**：天然对应同步时序块 `always @(posedge clk)` 中仅更新部分寄存器、其余寄存器保持原值的非阻塞赋值（NBA）语义！
- **自动生成投影函数与外延性定理（`@[ext]`）**：标注 `@[ext]` 后，证明两个状态相等 `s₁ = s₂` 可直接用 `ext` Tactic 拆解为各寄存器字段分别相等。
- **自动派生实例**：`deriving DecidableEq, Repr, Inhabited` 让生成的状态模型既能直接用 `#eval` 仿真执行（可执行规范！），也能在定理中做可判定相等比较。

### 2.2 `inductive`（归纳代数数据类型）—— 状态机枚举、四值逻辑与深嵌入 AST
- 在未来原生支持 SystemVerilog `typedef enum logic [1:0] {IDLE, BUSY, DONE} state_t;` 时，既可生成底层 `BitVec 2` 编码表示，也可生成同构的 `inductive` 枚举类型配合双射编码函数，使证明分情况讨论（`cases st`）极其清晰。
- 若需实现特定模块的四值逻辑（`0, 1, X, Z`）精确传播或深嵌入 Verilog IR，使用 `inductive FourVal` / `inductive Expr`。

### 2.3 `namespace` 与标识符转义（法国引号 `«...»`）
Verilog 允许转义标识符（如 `\bus[0].sig `）、以数字结合下划线的复杂生成块路径名（如 `genblk1[0].u_alu`），或者可能撞上 Lean 4 的保留关键字（如 `in`, `out`, `end`, `def`, `match`, `fun`, `open`, `init`, `where`, `type`）。

- **翻译器代码生成铁律**：
  1. 每个翻译出的 Verilog 模块包裹在独立的 `namespace <ModuleName> ... end <ModuleName>` 中，避免不同模块间的端口/寄存器字段重名冲突。
  2. 代码生成器必须维护一份 **Lean 4 保留字黑名单**，或者对含特殊字符（来自 `generate` 展开层次扁平化，如 `genblk1[0].x`）及命中保留字的标识符统一使用 **Lean 4 原生转义标识符 `«...»`**（例如 `«in» : BitVec 8`、`«genblk1[0].acc» : BitVec 16`）。在 Lean 4 中，`«in»` 是与普通标识符完全等价的一等合法标识符！

---

## 3. 参数化位宽（依赖类型 `W : Nat`）与具体化展开的选择

Verilog 模块常带参数：`module fifo #(parameter DW = 32, parameter DEPTH = 16) (...)`。Lean 4 是完整的依赖类型语言（Dependent Type Theory），`BitVec W` 中的位宽 `W : Nat` 可以是任意自然数表达式（如 `BitVec (DW + 1)` 或 `BitVec (Nat.clog2 DEPTH)`）。

在 `PPTV2L` 代码生成中有两种互补模式：
1. **具体化模式（Monomorphized / Elaborated Concrete Widths，默认主路径）**：
   - 针对具体流片顶层配置，Elaborator 已将所有 `parameter`、`localparam`、`$clog2`、`generate` 折叠为具体常数（如 `BitVec 32`、`BitVec 4`）。
   - **最大优势**：没有 `BitVec.cast` 依赖类型证明负担，且能 **100% 发挥 `bv_decide`（SAT Bit-blasting）的全自动证明威力**！
2. **参数化模式（Parameterized Dependent Widths，用于通用 IP 库定理）**：
   - 将模块参数保留为 Lean 函数的显式/隐式参数 `(W : Nat)`（必要时附带前置条件 `(hW : W > 0)`）。
   - **注意事项**：在 Lean 4 中 `BitVec ((W - 1) + 1)` 与 `BitVec W` 当 `W = 0` 时并不定义相等（因为 `Nat` 截断减法 `0 - 1 = 0`），不能依靠定义相等（Definitional Equality `rfl`）直接类型对齐，必须显式插入 `BitVec.cast (by omega)`！

---

## 4. 总函数约束（Totality）与硬件存储（Memory / RegFile）表示

1. **总函数与终止性**：Lean 4 逻辑内核要求所有参与推理的函数必须是**全定义且停机的（Total & Terminating）**。
   - 这也是为什么前端必须静态检测并拒绝**组合反馈环（Combinational Loops）**，并将静态有界 `for` 循环展开（或用 `Fin.foldl` / `Nat.fold` 表达）。
2. **存储器数组 `reg [DW-1:0] mem [0:DEPTH-1]` 的 Lean 4 表示选型**：
   - **容量较小或需送入 `bv_decide` 做有界模型检测时**：使用全函数 `BitVec AddrW → BitVec DW`（配合函数点更新 `fun addr => if addr == waddr then wdata else mem addr`）或固定长向量 `Vector (BitVec DW) DEPTH`。其中函数式数组 `Addr → Val` 对 SMT/等式推理（`grind` / `simp`）极其友好，天然满足读写公理（Read-over-Write）。
   - **需要 `#eval` 高性能可执行仿真时**：可使用 `Vector (BitVec DW) DEPTH`（底层基于连续内存 `Array` 并携带长度证明 `size = DEPTH`），提供 $O(1)$ 原地更新与越界安全访问。
