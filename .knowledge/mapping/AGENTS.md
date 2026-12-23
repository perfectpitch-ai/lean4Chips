# `.knowledge/mapping/` — Verilog-2005 → Lean 4 语义映射知识内核

本子目录定义了 `PPTV2L` 将 `IEEE Std 1364-2005` 可综合 RTL 翻译为 Lean 4 形式化模型时的**语义对齐契约、翻译算法与健全性保障规则**，直接连接 [`../verilog/`](../verilog/AGENTS.md) 与 [`../lean4/`](../lean4/AGENTS.md)。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件索引与阅读指南

1. [`01-architecture-and-embedding.md`](./01-architecture-and-embedding.md) — **翻译器总体语义架构与模块编码契约**
   - 确立“先完整 Elaboration 后生成 Lean 4”的流水线铁律、浅嵌入（Shallow Embedding）与深嵌入（Deep Embedding）的分工策略、同步电路模块在 Lean 4 中的标准接口契约（`Inputs`、`State`、`Outputs`、`init`/`reset`、`comb`、`step`）以及多层次子模块组合（Hierarchical Composition）方式。
2. [`02-expression-and-operator-map.md`](./02-expression-and-operator-map.md) — **两遍式表达式类型推导与全运算符精确映射表（核心必读）**
   - 给出可直接编码实现的两遍式（自底向上求自决定位宽与符号 + 自顶向下传播上下文位宽）形式化算法，提供覆盖全部 Verilog-2005 可综合运算符到 Lean 4 `BitVec` / `Bool` 的逐项翻译对照表，并规定除零、取模、动态切片越界等潜在不健全点的证明义务（Proof Obligation / Side-Condition）生成策略。
3. [`03-procedural-and-verification.md`](./03-procedural-and-verification.md) — **过程块纯函数化规约算法与端到端验证范例**
   - 详述连续赋值（`assign`）DAG 拓扑排序、组合过程块（`always @(*)`）向 SSA `let` 链与 `if-then-else` 树的静态展开与无 Latch 完备性检查、时序过程块（`always @(posedge clk)`）下一状态提取算法，并附带一个完整的 Verilog-2005 参数化同步计数器 → Lean 4 代码 + 不变量/单步性质定理证明的端到端基准范例。
4. [`04-preprocessing-and-elaboration-rules.md`](./04-preprocessing-and-elaboration-rules.md) — **Verilog-2005 预处理指令与 Elaboration（参数/生成块展开）前端边界规范**
   - 界定 `` `include ``、`` `define ``/`` `ifdef ``、`` `default_nettype none ``、`parameter`/`localparam`/`defparam`、`generate if/for`、局部作用域寄存器拍平与端口连接适配器 `portConn` 在前端预处理器与 Lean 4 `Verilog05` 模型之间的精确分工。

## 子目录情况

当前目录下无更深层子目录。若后续新增子目录，必须按项目规范创建对应的 `AGENTS.md`。
