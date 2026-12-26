# `./basic/Verilog05/` — `Verilog05` 命名空间语义底座入口

本子目录承载面向 **Verilog-2005（`IEEE Std 1364-2005`）** 标准的完整五层语义底座（数据层、信号层、逻辑层、模块嵌套层、参数与生成扩展层）以及高可读语法记号和自动证明策略，所有对外类型、算子与定理均置于 **`namespace Verilog05`** 下。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 顶层模块文件与子目录索引

| 路径 | 类型 | 作用与内容说明 |
| :--- | :---: | :--- |
| [`./Prelude.lean`](./Prelude.lean) | **纯可综合一站式总入口** | 聚合导出 `Basic`、`Signal`、`Logic`、`Syntax`、`Tactic`、`Module`、`ParamGen` 全部纯可综合硬件定义（保持核心“数据 → 信号 → 逻辑 → 模块”零非可综合污染）；上层纯 RTL 模块仅需 `import Verilog05.Prelude` + `open Verilog05`。 |
| [`./SysTasks.lean`](./SysTasks.lean) | **系统调用扩展层（按需导入）** | 独立承载 IEEE 1364-2005 第 17–18 章系统任务与函数：四态 `%h`/`%b`/`%0d` 格式化与单趟 `O(w)` 线性折叠 `ofHexStr`、`$time`/`$stime`、纯函数事件流 `SysTrace`（`$display`/`$write`/`$strobe`/`$monitor`/`$stop`/`$finish` 控制台渲染及 `stopFlag` 安全断言投射）、支持注释与 `@addr` 的尾递归纯函数 `$readmemh`/`$readmemb`（适配长镜像在内核 `decide` 下的有限向量验证）、`$dumpfile`/`$dumpvars` 与确定性 `$random`。 |
| [`./NonSynth.lean`](./NonSynth.lean) | **不可综合语法、伴随挂载与黑箱桩层（按需导入）** | 独立承载 `initial` 双初态开关（`InitMode.asicX` / `simInitial`）与分段激励、全因果结构递归记忆化的闭环反应式 Testbench 驱动器 `runClosedLoopTB`（支持多拍 `task`/`@(posedge clk)`/`wait`）、`#delay` 剥离与微拍时钟发生器 `clockGen`/`always_tick_posedge`、`force`/`release`（`withForce`）、`specifyBlock`、伴随 Debug 文件分离原语（`ProbedModule`/`DebugSidecar`/`attachDebug`）及通用无源码黑箱空壳与规格契约（`blackBoxStubModule`/`BlackBoxSpec`）。 |
| [`./Basic.lean`](./Basic.lean) | Layer 1 聚合入口 | 导出 [`./Basic/`](./Basic/) 下的四态数据类型、全套 IEEE 1364-2005 运算符、`VVal` 及 `integer` / `genvar` / `parameter` / `localparam` / `clog2`。 |
| [`./Signal.lean`](./Signal.lean) | Layer 2 信号层 | 定义离散周期信号流 `Signal α := Nat → α` 及保留原名的 **`wire`**、**`uwire`**、**`tri`**、**`reg`**、**`integer_reg`**，实现逐周期零延迟运算符提升与多周期波形表渲染 `Signal.renderWaveTable`。 |
| [`./Logic.lean`](./Logic.lean) | Layer 3 聚合入口 | 导出 [`./Logic/`](./Logic/) 下的组合逻辑与时序逻辑原语。 |
| [`./Syntax.lean`](./Syntax.lean) | 可读性语法优化层 | 提供 `open Verilog05` 后生效、**优先级与结合性严格对齐 IEEE 1364-2005 表 5-4** 的 Verilog 风格 `scoped` 运算符（`!ᵥ, &ᵥ, ~&ᵥ, \|ᵥ, ~\|ᵥ, ^ᵥ, ~^ᵥ, ^^^~, <<ᵥ, >>ᵥ, >>>ᵥ, <ᵥ, <=ᵥ, >ᵥ, >=ᵥ, ==ᵥ, !=ᵥ, ===ᵥ, !==ᵥ, &&ᵥ, \|\|ᵥ`）、右结合三目条件 `c ?ᵥ t : f`、原生切片后缀 `x⟦hi : lo⟧` / `x⟦k⟧` / `x⟦base +: w⟧` / `x⟦base -: w⟧`、大端升序 `[0:7]` 与非零偏移 `[11:4]` 位选（`sliceAsc/bitAsc/sliceDescOff/bitDescOff`）、`repBit`、`splitHiLo` 与 `add3Ctx`。 |
| [`./Tactic.lean`](./Tactic.lean) | 自动证明策略层 | 定义 `v05_decide` / `v05_decide [defs...]` 一键四态硬件自动化证明宏（自动外延拆解、`bne` 相等归一化、保护原生 `BitVec` 符号移位不被展开为 `.toNat`、代入二值假设并调用 `bv_decide` 证书核验）。 |
| [`./Module.lean`](./Module.lean) | Layer 4 模块嵌套层 | 定义顶层信号束硬件模块 **`Module InPorts OutPorts`**（对应 `module ... endmodule`，通过 `Module.instantiate` 例化子模块、通过 `portWire` 调用 `assign` 完成信号级端口隐式位宽/符号转换，内部私有 `reg` 完全封装不外泄），同时保留状态机级 `VModule I S O`、`MooreModule` 与 `portConn` 供参考模型对照使用。 |
| [`./ParamGen.lean`](./ParamGen.lean) | Layer 5 参数生成层 | 提供常量幂运算 `vpow`（`2**LEVELS`）、条件/多路生成 `generateIf` / `generateCase` 与二维解包线网/寄存器数组 `UnpackedArray`。 |
| [`./BasicDemo.lean`](./BasicDemo.lean) | 基础演示模块 | 展示 1-bit `Logic4`、多比特 `LogicVec` 四态求值与 `bv_decide` 证明示例。 |
| [`./Basic/`](./Basic/) | 子目录（见 [`./Basic/AGENTS.md`](./Basic/AGENTS.md)） | Layer 1 底层四态数据与运算分模块实现（`Logic4.lean`、`FourVec.lean`、`Ops.lean`、`VVal.lean`）。 |
| [`./Logic/`](./Logic/) | 子目录（见 [`./Logic/AGENTS.md`](./Logic/AGENTS.md)） | Layer 3 组合逻辑（`Combinational.lean`）与时序逻辑（`Sequential.lean`）分模块实现。 |
