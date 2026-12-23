# `./basic/Verilog05/` — `Verilog05` 命名空间语义底座入口

本子目录承载面向 **Verilog-2005（`IEEE Std 1364-2005`）** 标准的完整五层语义底座（数据层、信号层、逻辑层、模块嵌套层、参数与生成扩展层）以及高可读语法记号和自动证明策略，所有对外类型、算子与定理均置于 **`namespace Verilog05`** 下。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 顶层模块文件与子目录索引

| 路径 | 类型 | 作用与内容说明 |
| :--- | :---: | :--- |
| [`./Prelude.lean`](./Prelude.lean) | **一站式总入口** | 聚合导出 `Basic`、`Signal`、`Logic`、`Syntax`、`Tactic`、`Module`、`ParamGen` 全部定义；上层模块仅需 `import Verilog05.Prelude` + `open Verilog05` 即可使用全套底座。 |
| [`./Basic.lean`](./Basic.lean) | Layer 1 聚合入口 | 导出 [`./Basic/`](./Basic/) 下的四态数据类型、全套 IEEE 1364-2005 运算符、`VVal` 及 `integer` / `genvar` / `parameter` / `localparam` / `clog2`。 |
| [`./Signal.lean`](./Signal.lean) | Layer 2 信号层 | 定义离散周期信号流 `Signal α := Nat → α` 及保留原名的 **`wire`**、**`uwire`**、**`tri`**、**`reg`**、**`integer_reg`**，实现逐周期零延迟运算符提升与多周期波形表渲染 `Signal.renderWaveTable`。 |
| [`./Logic.lean`](./Logic.lean) | Layer 3 聚合入口 | 导出 [`./Logic/`](./Logic/) 下的组合逻辑与时序逻辑原语。 |
| [`./Syntax.lean`](./Syntax.lean) | 可读性语法优化层 | 提供 `open Verilog05` 后生效的 Verilog 风格 `scoped` 运算符（`!ᵥ, &ᵥ, \|ᵥ, ^ᵥ, <<ᵥ, >>ᵥ, >>>ᵥ, <ᵥ, <=ᵥ, >ᵥ, >=ᵥ, ==ᵥ, !=ᵥ, ===ᵥ, !==ᵥ, &&ᵥ, \|\|ᵥ`）、右结合三目条件 `c ?ᵥ t : f`、原生切片后缀 `x⟦hi : lo⟧` / `x⟦k⟧` / `x⟦base +: w⟧` / `x⟦base -: w⟧`、单比特四态复制 `repBit`、左值拼接解构 `VVal.splitHiLo` 与三操作数上下文加法 `VVal.add3Ctx`。 |
| [`./Tactic.lean`](./Tactic.lean) | 自动证明策略层 | 定义 `v05_decide` / `v05_decide [defs...]` 一键四态硬件自动化证明宏（自动外延拆解、保护原生 `BitVec` 符号移位不被展开为 `.toNat`、代入二值假设并调用 `bv_decide` 证书核验）。 |
| [`./Module.lean`](./Module.lean) | Layer 4 模块嵌套层 | 定义硬件模块结构 `VModule I S O`（`mkComb`, `mkSeq`, `step`, `out`, `stateStream`, `run`, `compose`, `simulate`）、通用无限周期归纳验证定理 `VModule.invariant`、消除假组合环的 `MooreModule` 以及遵循 IEEE 1364 Sec 12.3.3 的端口连接适配器 `portConn`。 |
| [`./ParamGen.lean`](./ParamGen.lean) | Layer 5 参数生成层 | 提供常量幂运算 `vpow`（`2**LEVELS`）、条件生成 `generateIf` 与二维解包线网/寄存器数组 `UnpackedArray`。 |
| [`./BasicDemo.lean`](./BasicDemo.lean) | 基础演示模块 | 展示 1-bit `Logic4`、多比特 `LogicVec` 四态求值与 `bv_decide` 证明示例。 |
| [`./Basic/`](./Basic/) | 子目录（见 [`./Basic/AGENTS.md`](./Basic/AGENTS.md)） | Layer 1 底层四态数据与运算分模块实现（`Logic4.lean`、`FourVec.lean`、`Ops.lean`、`VVal.lean`）。 |
| [`./Logic/`](./Logic/) | 子目录（见 [`./Logic/AGENTS.md`](./Logic/AGENTS.md)） | Layer 3 组合逻辑（`Combinational.lean`）与时序逻辑（`Sequential.lean`）分模块实现。 |
