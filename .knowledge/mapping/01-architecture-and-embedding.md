# PPTV2L 总体语义架构与模块编码契约

本文件规定 `Verilog-2005 -> Lean 4` 的顶层架构选型、模块状态机接口规范以及层次化子模块例化的组合契约。

---

## 1. 核心架构原则：Elaboration 前置 + 浅嵌入为主干

### 1.1 为什么必须在 Elaboration 之后翻译到 Lean 4？
Verilog 源码级 AST 含有宏条件编译、跨层级 `parameter` 覆盖、`$clog2` 常量函数求值、`generate if/for` 条件生成以及端口隐式位宽截断/扩展。直接在未展开源码上做语法级一对一字面翻译，在遇到真实流片代码时会立刻崩溃。
- **铁律**：`PPTV2L` 必须先完成完整的 **Verilog-2005 Elaboration 与两遍式上下文位宽/符号标注**，得到所有线网位宽确定、所有隐式符号/零扩展已显式化的带类型 RTL 中间表示（Typed RTL IR），再由后端确定性地发射（Emit）Lean 4 代码。

### 1.2 浅嵌入（Shallow Embedding）vs 深嵌入（Deep Embedding）选型
| 维度 | 浅嵌入（Shallow Embedding — **PPTV2L 默认主输出**） | 深嵌入（Deep Embedding — 可选元理论支撑层） |
| :--- | :--- | :--- |
| **核心思想** | 将每个 Verilog 模块直接翻译为原生 Lean 4 `structure`（端口与状态）和纯函数 `BitVec` 表达式。 | 在 Lean 4 中定义 `inductive VExpr / VStmt` AST 类型及求值器 `eval : Env → VExpr → Val`。 |
| **证明体验** | **极佳**：可直接无缝调用 `bv_decide`、`grind`、`simp`，无解释器拆包开销，人类工程师可读性极高。 | 每次证明具体电路性质都需穿透 AST 查找环境和类型检查，难以直接喂给 `bv_decide`。 |
| **适用目标** | **流片芯片具体 RTL 模块的功能验证、等价性检查（LEC）、安全不变量证明**（本项目终极目标！）。 | 证明翻译器某项优化 Pass 自身的元理论健全性。 |

**架构决策**：`PPTV2L` 的主输出采用**强类型浅嵌入（Typed Shallow Embedding over `BitVec` & `Bool`）**。

---

## 2. 单时钟域同步 RTL 模块的标准 Lean 4 接口契约

对于每一个经 Elaboration 后的 Verilog 模块 `M`，翻译器在 `namespace M ... end M` 下生成一套标准化的四元组（数据类型 + 纯函数），保证所有模块具有统一的组合与验证接口：

### 2.1 数据结构契约
1. **输入端口束 `Inputs`**（排除主采样时钟端口 `clk`！）：
   - **重要约定**：在同步周期精确（Cycle-accurate）模型中，采样时钟边沿 `posedge clk` 本身对应状态转移函数 `step` 的**一次调用**，因此主时钟 `clk` **不作为 `Inputs` 的普通组合数据字段**（复位信号 `rst` / `rst_n` 则保留在 `Inputs` 中以精确刻画复位周期与正常工作周期的转移语义！）。
   - 单比特控制信号与 1-bit 端口：为保持与 Verilog `[0:0]` 及按位拼接 `{ctrl, data}` 的绝对一致性，**推荐内部统一用 `BitVec 1` 表示所有 1-bit 线网/端口**（并提供布尔谓词辅助函数如 `isTrue (x : BitVec 1) : Bool := x == 1#1`），避免 `Bool` 与 `BitVec 1` 频繁来回转换遗漏位宽语义。
2. **状态结构体 `State`**：
   - 收纳该模块自身的全部时序寄存器（在 `always @(posedge clk ...)` 中被 `<=` 赋值的 `reg` 及存储器数组），**以及所有被例化子模块的状态字段**（例如 `u_fifo : Fifo.State`）。
   - 若模块为纯组合电路（无任何寄存器且无有状态子模块），可省略 `State`（或定义为 `Unit`），仅生成 `comb : Inputs → Outputs`。
   - 标注 `@[ext]` 与 `deriving DecidableEq, Repr, Inhabited`（若包含函数型大数组无法派生 `DecidableEq`，则仅对标量/向量字段派生）。
3. **输出端口束 `Outputs`**（及可选的内部调试/断言探针束 `Wires`）：
   - 收纳该模块全部 `output` 端口对应的 `BitVec W` 字段。
4. **安全侧条件谓词 `WellFormed` / `SafeStep`（用于除零等运行时健全性检查）**：
   - 当模块内含除法 `/`、取模 `%`、`full_case` 属性或动态数组写操作时，自动生成 `stepSafe (s : State) (inp : Inputs) : Prop` 记录本拍未触发 Verilog `'bx` 未定义行为的全部条件（详见 [`02-expression-and-operator-map.md`](./02-expression-and-operator-map.md)）。

### 2.2 核心语义函数契约（完美解耦 Mealy / Moore 输出与寄存器更新！）

芯片 RTL 中既有直接由当前寄存器驱动的输出（Moore 型），也有依赖当拍输入经组合逻辑直通的输出（Mealy 型）。最干净、无重复计算且防止把“下一拍寄存器值”误当成“当拍输出值”的标准拆分如下：

```lean
namespace MyModule

@[ext]
structure Inputs where
  rst_n : BitVec 1
  en    : BitVec 1
  din   : BitVec 8
  deriving DecidableEq, Repr, Inhabited

@[ext]
structure State where
  acc   : BitVec 8
  u_sub : SubMod.State   -- 层次化子模块状态内嵌
  deriving DecidableEq, Repr, Inhabited

@[ext]
structure Outputs where
  dout  : BitVec 8
  valid : BitVec 1
  deriving DecidableEq, Repr, Inhabited

/-- 当拍组合求值：给定当拍寄存器旧值 `s` 与当拍输入 `inp`，
    按拓扑序一次性算出所有内部组合线网、当拍输出 `Outputs` 以及待锁存的下一拍状态 `State`。 -/
@[simp]
def eval (s : State) (inp : Inputs) : State × Outputs :=
  -- 1. 按拓扑序求值组合逻辑与子模块当拍输出
  let sub_inp : SubMod.Inputs := { ... }
  let sub_out : SubMod.Outputs := SubMod.outputs s.u_sub sub_inp
  let comb_sum : BitVec 8 := s.acc + inp.din
  -- 2. 计算各时序单元的下一拍状态（NBA `<=` 统一读取旧状态 `s` 与当拍组合线网）
  let next_sub : SubMod.State := SubMod.step s.u_sub sub_inp
  let next_acc : BitVec 8 :=
    if inp.rst_n == 0#1 then 0#8
    else if inp.en == 1#1 then comb_sum
    else s.acc
  let s' : State := { s with acc := next_acc, u_sub := next_sub }
  -- 3. 组装当拍输出（注意读取的是旧状态 `s.acc`，绝不是 `next_acc`！）
  let out : Outputs := { dout := s.acc, valid := inp.en }
  (s', out)

/-- 当拍组合输出投影函数 -/
@[simp]
def outputs (s : State) (inp : Inputs) : Outputs := (eval s inp).2

/-- 时钟有效沿状态转移函数 -/
@[simp]
def step (s : State) (inp : Inputs) : State := (eval s inp).1

/-- 多周期轨迹执行函数（供 BMC 与归纳证明使用） -/
def run (s₀ : State) : List Inputs → State
  | [] => s₀
  | inp :: rest => run (step s₀ inp) rest

end MyModule
```

---

## 3. 层次化子模块组合（Hierarchical Module Composition）的拓扑约束

当父模块例化子模块 `SubMod u_sub (.a(w1), .y(w2))` 时，注意避免假性模块级环路（False Module-Level Cycle）：
- 若子模块的输出 `y` 是**纯寄存器输出（Moore Output，仅依赖 `s.u_sub` 而不依赖 `sub_inp.a`）**，即使父模块把 `w2` 又经过组合逻辑连回 `w1`，真实电路中也**不存在组合环**！
- 因此，代码生成器应为每个模块区分生成（或在拓扑排序时按端口依赖图切分）：
  - 若 `SubMod.outputs` 不依赖某个输入端口，或将其拆分为仅依赖 `State` 的 Moore 输出与依赖 `Inputs` 的 Mealy 输出，父模块即可先求值子模块的 Moore 输出，再计算子模块的输入 `sub_inp`，最后调用 `SubMod.step s.u_sub sub_inp` 更新子模块状态！
- **端口连接的位宽隐式转换（极易遗漏）**：
  - 输入端口 `.port_in(actual_expr)`：按赋值语义 `port_in = actual_expr` 执行两遍式位宽/符号对齐！
  - 输出端口 `.port_out(actual_lhs)`：按赋值语义 `actual_lhs = port_out` 执行两遍式位宽/符号对齐！

---

## 4. 异步复位与多时钟域路线图

1. **第一阶段（单主时钟同步周期模型）**：
   - 对于 `always @(posedge clk or negedge rst_n) if (!rst_n) q <= 0; else q <= d;`：只要复位信号 `rst_n` 在同步验证环境中按拍采样（标准 RTL 形式化验证工具如 JasperGold / VC Formal 的默认同步时钟建模方式），其在周期边界上的状态更新直接等价于 `if inp.rst_n == 0#1 then 0#W else d`。
   - **重要校验**：前端必须校验异步复位分支 `if (!rst_n)` 的赋值右端**全部是编译期常量**（符合 `IEEE 1364.1` 触发器综合铁律；若右端含非常量信号，综合器无法映射为标准异步复位 DFF，必须报错！）。
2. **后续扩展（跨时钟域 CDC / 异步毛刺复位）**：
   - 可额外提供细粒度事件级步进函数 `asyncReset (s : State) : State` 以单独验证异步复位立即生效时的输出毛刺安全性。
