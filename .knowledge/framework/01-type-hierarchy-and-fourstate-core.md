# `Verilog05` 分层类型架构、四态双平面编码与核心 API 手册

> 一站式导入入口：在任何电路翻译或形式化验证文件中只需编写：
> ```lean
> import Verilog05.Prelude
> open Verilog05
> ```

---

## 1. 模块分层总览（对标 `plans.md` Phase 1–5）

| 层级 | 代码模块 | 核心职责 |
| :--- | :--- | :--- |
| **Phase 1：四态数据与运算层** | `Verilog05.Basic.Logic4`<br>`Verilog05.Basic.FourVec`<br>`Verilog05.Basic.Ops`<br>`Verilog05.Basic.VVal` | 1-bit 四态 `{0,1,x,z}`、双 `BitVec w` 位平面 `FourVec w`、全套 IEEE 1364-2005 四态算术/逻辑/比较/移位/`+:`/`-:` 切片、带符号性 `VVal s w`，以及原名类型 `integer`、`genvar`、`parameter`、`localparam`、`clog2`。 |
| **Phase 2：时序信号类型层** | `Verilog05.Signal` | `Signal α := Nat → α`（周期索引离散流），保留原名的 `wire w s`、`uwire w s`、`tri w s`、`reg w s`、`integer_reg`，逐拍提升算子与 ASCII 波形采样器 `Signal.renderWaveTable`。 |
| **Phase 3：组合与时序逻辑层** | `Verilog05.Logic.Combinational`<br>`Verilog05.Logic.Sequential` | 不改周期的 `assign`、`always_star`/`always_comb`、`MuxMergeable`、`vif`、`vcase`、`vcasez`、`vfor`（`integer`）、`generateFor`/`generateFold`（`genvar`）、`triBus`；改周期（`t ↦ t+1`）的 `HasInitX`（上电默认 `'bx`）、`always_posedge`/`negedge`、`always_posedge_rst`/`rstn`、`RegMem` 及 `always_posedge_invariant`。 |
| **Phase 4：模块与层次化嵌套层** | `Verilog05.Module` | 顶层信号级模块 **`Module InPorts OutPorts`**（自顶向下串联 `Logic` → `Signal` → `Basic`：端口结构体直接持有 `wire` / `reg`，通过 `Module.instantiate` 层次化例化、通过 `portWire` 调用 `assign` 完成信号级端口转换，内部寄存器完全封装）；同时保留单拍状态机结构 `VModule I S O`、`MooreModule` 与值级 `portConn` 供 `GoldenCases` 对照。 |
| **Phase 5 & 优化层：参数生成、可读语法与自动证明** | `Verilog05.ParamGen`<br>`Verilog05.Syntax`<br>`Verilog05.Tactic` | `vpow`、`generateIf`、`UnpackedArray`；Verilog 原生风格 `scoped` 记号（`c ?ᵥ t : f`、`x⟦hi : lo⟧`、`x⟦k⟧`、`x⟦base +: w⟧`、`==ᵥ`、`&&ᵥ` 等、`repBit`、`splitHiLo`、`add3Ctx`）；四态硬件一键 SAT 证明策略 `v05_decide`。 |

---

## 2. 双 `BitVec w` 四态无冗余双射编码（`FourVec w`）

`FourVec w` 由两个原生 `BitVec w` 字段组成：
```lean
@[ext] structure FourVec (w : Nat) : Type where
  val : BitVec w
  xz  : BitVec w
```

每一位 `i` 的编码满足 $2^2 = 4$ 态**严格双射（无非法状态、无需额外不变式证明负担）**：

| Verilog 四态比特 | `(val[i], xz[i])` | 物理含义 | 掩码提取辅助函数 |
| :---: | :---: | :--- | :--- |
| `1'b0` | `(0, 0)` | 确定逻辑低电平 | `a.isZeroMask := (~~~a.val) &&& (~~~a.xz)` |
| `1'b1` | `(1, 0)` | 确定逻辑高电平 | `a.isOneMask  := a.val &&& (~~~a.xz)` |
| `1'bx` | `(0, 1)` | 未知/冲突/越界/未初始化态 | `a.isXMask    := (~~~a.val) &&& a.xz` |
| `1'bz` (`?`) | `(1, 1)` | 高阻三态 / `casez` 通配符 | `a.isZMask    := a.val &&& a.xz` |

### 该双射编码的核心工程优势
1. **二值退化零开销**：当 `a.isTwoState`（即 `a.xz == 0#w`）成立时，`a.val` 直接就是该硬件向量的真实二进制 `BitVec w` 值！
2. **四态符号扩展天然同构**：`FourVec.signExtend v a := { val := a.val.signExtend v, xz := a.xz.signExtend v }` 自动按 IEEE 1364-2005 表 4-1 将原最高位的 `0 / 1 / x / z` 精确复制到所有新增高位。
3. **单比特四态复制免类型强转**：`repBit W (b : VVal s 1) := ⟨b.vec.signExtend W⟩ : VVal .unsigned W`，直接避免 `replicate` 产生的 `1 * W` 依赖类型转换（`cast`），100% 原生兼容 `bv_decide`。
4. **全运算符硬件精确 X 传播**：
   - 按位与/或保留确定控制位（`0 & x = 0`, `1 | x = 1`），已通过 `FourVec.getBit_band/bor/bxor/bnot/wireResolve` 形式化证明与 1-bit 真值表逐位同构；
   - 算术运算（`+`, `-`, `*`, `/`, `%`）具有全位宽 X 传染性，且除零/模零精确输出 `allX w`；
   - 逻辑相等 `a ==ᵥ b`（`FourVec.veq`）：只要任一共同二值位不相等即输出确定 `1'b0`（如 `4'b10x0 == 4'b0000` 为 `1'b0` 而非 `1'bx`）；全等 `a ===ᵥ b`（`caseEq`）逐位精确比较两平面，永不产出 `'bx`；
   - 三目选择 `c ?ᵥ t : f` / `vif c t f`（`FourVec.mux`）：当 `c` 为 `'bx`/`'bz` 时，对 `t` 与 `f` 逐位合并（两分支同为确定 `0` 保 `0`，同为确定 `1` 保 `1`，其余置 `x`），消除传统 RTL 仿真器的 **X-optimism 漏报隐患**；
   - 动态切片 `x⟦base +: len⟧` / `x⟦base -: len⟧`：完全基于纯 `BitVec` 掩码移位实现，越界位或 `base` 含 `x`/`z` 时严格按标准填充 `'bx`。

---

## 3. 原名数据类型与信号/模块契约速查

- **值级原名类型**：
  - `VVal .unsigned w` / `VVal .signed w`：带符号标签的 `w` 位四态值
  - `integer := VVal .signed 32`
  - `genvar := Int`
  - `parameter (α := Nat) := α`、`localparam (α := Nat) := α`
  - `clog2 (n : Nat) : Nat`、`vpow (base exp : Nat) : Nat`
- **信号级原名类型**（`Signal α := Nat → α`）：
  - `wire w s`、`uwire w s`、`tri w s`、`reg w s`、`integer_reg`
- **模块级顶层标准结构**（`Module InPorts OutPorts`，自顶向下串联全栈底座）：
  - 端口束定义：`structure FooIn` / `structure FooOut` 的每个字段均为原名信号（`wire w s` / `reg w s`，直接保留 Verilog 中 `output wire` 与 `output reg` 的类型区分！）
  - 模块构造：`def foo : Module FooIn FooOut := Module.mk fun inp => ...`（内部私有 `reg` 通过 `always_posedge` / `always_posedge_rst` 封闭在闭包内，内部组合网络通过 `assign` / `always_star` 构造为 `wire`）
  - 子模块例化：`let sub_o := Module.instantiate "u_sub" child_mod { port := portWire W S actual_sig }`（`portWire` 底层直接调用 `assign W S` 完成信号级位宽扩展/截断与符号重标）
- **单拍状态机对照结构**（`VModule I S O`，用于 `GoldenCases` 参考模型）：
  - 纯组合模块：`VModule.mkComb (combFn : I → O) : VModule I Unit O`（`State = Unit`）
  - 时序模块：`VModule.mkSeq [HasInitX S] (evalFn : S → I → S × O) : VModule I S O`（或显式指定声明初值 `{ init := ..., eval := ... }`）
  - 信号流投射：`m.run : Signal I → Signal O`
  - 值级子模块例化：`let (next_sub, sub_out) := child.eval s.sub { port := portConn W S actual }`
