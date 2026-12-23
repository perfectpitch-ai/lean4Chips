# Verilog-2005 预处理指令与 Elaboration（参数/生成块展开）前端边界规范

本文档对应 [`../../plans.md`](../../plans.md) 第 5 阶段，明确界定从原始 `.v` RTL 工程文件进入 `Verilog05` Lean 4 语义模型前的**前端预处理（Preprocessing）与静态展开（Elaboration）职责边界**。

---

## 1. 核心架构划分：前端吸收 vs. Lean 4 保留

可流片芯片 RTL 中包含大量文本级宏与结构生成语法。为兼顾**形式化验证的确定性**与**生成 Lean 4 代码的人类可读性**，采取“**纯文本宏在前端消解，有意义的硬件参数/循环结构在 Lean 4 层尽可能保留结构同构**”的分层策略：

| Verilog-2005 语法特性 | 标准章节 | 处理层级 | 对译到 Lean 4 `Verilog05` 的形态 |
| :--- | :---: | :--- | :--- |
| `` `include "header.vh" `` | Sec 19.5 | **前端预处理器完全展开** | 按搜索路径（`-I`）内联展开头文件内容，保留源文件名与行号映射以便在 Lean 注释中溯源。 |
| `` `define `` / `` `ifdef `` / `` `elsif `` / `` `ifndef `` | Sec 19.3–19.4 | **前端预处理器求值消解** | 条件编译分支在前端根据构建宏集剪枝；若某具名常量宏代表协议常数，可额外在 Lean 中导出同名 `localparam` / `def` 常量提升可读性。 |
| `` `default_nettype none `` / `` `resetall `` | Sec 19.2 | **前端静态语义检查** | 前端强制执行“未显式声明线网即报错”（杜绝拼写错误隐式生成 1-bit `wire`），检查通过后无需在 Lean 中生成冗余代码。 |
| `` `timescale 1ns / 1ps `` | Sec 19.8 | **前端忽略（记录元数据）** | RTL 同步周期模型以离散时钟拍 `t : Nat` 为时间轴，物理延时 `#d` 不进入可综合形式化模型。 |
| `(* attr = "val" *)` 属性注解 | Sec 2.8 | **前端保留为文档注释** | 如 `(* srl_style = "register" *)` 转为 Lean 注释，不影响功能等价性。 |
| `parameter` / `localparam`（含字符串参数与 `$clog2`、`2**L`） | Sec 3.11 / 17.11 | **保留为 Lean 函数参数或特化实例** | 见 `GoldenCases/PriorityEncoder.lean`、`ServAlu.lean`、`ServCsr.lean`：使用 `parameter`、`localparam`、`clog2`、`vpow` 保持参数化函数签名；对具体待证配置生成 `abbrev` 特化实例供 `v05_decide` 位爆破。 |
| `defparam` 与 `#(.P(v))` 实例参数重载 | Sec 12.2 | **前端 Elaboration 解析绑定** | 前端完成跨层次 `defparam` 与命名/位置参数求值后，在父模块例化子模块 `child P_val` 时显式传入求值后的实参。 |
| `generate if / case` | Sec 12.4 | **分情况映射** | 1. 若两分支端口与寄存器状态集合相同（如 `axis_frame_len` 中 `KEEP_ENABLE`）：直接在 Lean 中保留 `generateIf COND thenBranch elseBranch`；<br>2. 若不同分支声明了**局部作用域寄存器**或改变了信号位宽（如 `serv_bufreg` 中 `W=1` vs `W=4` 的 `lsb`, `data_tail`）：由前端按目标配置特化展开为对应状态结构体的 `VModule`。 |
| `generate for (genvar g = ...)` | Sec 12.4.1 | **保留 `generateFold` / `generateFor` + `UnpackedArray`** | 见 `GoldenCases/PriorityEncoder.lean`：保留 `genvar` 循环折叠与 `UnpackedArray`，既维持与原 RTL 树/阵列代码的工整对应，又能在具体参数下由 `simp` 自动完全展开供 `v05_decide` 求解。 |
| 过程块内静态有界 `for (integer i = ...)` | Sec 9.6 | **保留 `vfor count init body`** | 见 `GoldenCases/AxisFrameLen.lean`、`AxisCrosspoint.lean`：循环变量类型严格保持 `integer`（32 位有符号四态 `VVal .signed 32`），在编译期静态循环次数下自动展开。 |

---

## 2. 层次化模块例化与作用域命名规范

1. **命名块拍平（Hierarchical Scope Flattening）**：
   当 `generate` 命名块（如 `begin : gen_lsb_w_4`）内声明了局部 `reg` 或 `wire` 时，若与外层同名信号冲突，按 IEEE 1364 第 12.4.3 节层次路径重命名为 `<block_name>_<sig_name>`；无冲突时保留原名以最大化可读性。
2. **端口位宽与符号适配铁律（Sec 12.3.3）**：
   - 输入端口 `.formal_in(actual_expr)` 等价于连续赋值 `formal_in = actual_expr`，统一通过 `portConn targetW targetS actual_expr` 转换（扩展符号由**右端 `actual_expr`** 决定！）；
   - 输出端口 `.formal_out(actual_lhs)` 等价于连续赋值 `actual_lhs = formal_out`，同样通过 `portConn lhsW lhsS sub_out.formal_out` 转换（扩展符号由**子模块 `formal_out`** 决定！）。
3. **无假性模块级组合环（Module-Level Apparent Cycle Splitting）**：
   若子模块为纯寄存器输出（Moore 输出）且其输出经父模块组合逻辑反馈回该子模块输入，使用 `Verilog05.MooreModule` 将 `mooreOut : S → O_moore` 与状态更新 `eval : S → I → S × O_mealy` 拆分为两步调用，避免将合法同步电路误判为组合环。
