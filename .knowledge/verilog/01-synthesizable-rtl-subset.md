# Verilog-2005 可流片可综合 RTL 子集边界与前端流水线

参考基准：
- **语法与求值语义**：`IEEE Std 1364-2005` (*IEEE Standard for Verilog Hardware Description Language*)
- **可综合硬件映射裁剪**：`IEEE Std 1364.1-2002` (*IEEE Standard for Verilog Register Transfer Level Synthesis*)

`PPTV2L` 面向**可流片芯片级全工程**的形式化验证：在第一阶段（及 `tranx --mode=strict-rtl` 纯可综合门禁模式）下，前端严格界定**核心可综合支持子集（Supported Synthesizable Subset）**与**非可综合拦截集**；而在第二阶段扩展（[`../../plans.md`](../../plans.md) Phase 7–11）中，工程内夹带的**调试代码（`$display`/`$stop`/`translate_off`）、不可综合仿真与 Testbench 代码（`#delay`/`initial`/`$readmemh`/多拍事件控制）及黑箱 IP 模块（仅提供行为仿真版或无源码空壳）**则通过正交的 `rtl-debug`、`sim-behavioral` 与 `blackbox-ip` 分级模式安全接入，从而既保护纯可综合核心语义零污染，又覆盖完整芯片源码树。

---

## 1. 预处理与编译指令规范（Section 19）

芯片级 RTL 重度依赖跨文件编译宏与条件编译，翻译器前端（或所集成的前端）**必须**在语法分析前完整执行预处理：

- **必须支持**：
  - `` `define `` / `` `undef ``（含带参宏与多行续行符 `\`）
  - `` `ifdef `` / `` `ifndef `` / `` `elsif `` / `` `else `` / `` `endif ``（支持嵌套）
  - `` `include "filename" ``（按 include 搜索路径解析）
  - `` `begin_keywords "1364-2005" `` / `` `begin_keywords "1364-2001" `` / `` `end_keywords ``（`1364-2005` 新增，用于混编遗留 IP 时的保留字切换）
  - 属性注解 `(* attr_name = value *)`（可解析并保留在 AST 元数据中，如 `(* full_case *)` 需触发形式化告警，见 `03-scheduling-and-rtl-semantics.md`）
- **可忽略（解析但不影响逻辑功能语义）**：
  - `` `timescale ``、`` `celldefine `` / `` `endcelldefine ``、`` `default_nettype none ``（注：**强烈建议支持检查 `` `default_nettype none ``**，因为流片项目常用它禁止隐式 1-bit `wire` 声明以防拼写错误！）

---

## 2. 模块、层次与 Elaboration 结构（Section 12）

| 语法类别 | 支持范围与 `1364-2005` 关键特性 | 前端处理要求 |
| :--- | :--- | :--- |
| **模块与端口声明** | 同时支持 **ANSI-C 风格**（`module m #(parameter W=8) (input wire [W-1:0] a, output reg [W-1:0] y);`）与 **非 ANSI 传统风格**（端口列表仅写名称，方向与类型在模块体内声明）。 | 统一归一化为带方向（`input` / `output` / `inout`）、符号性、位宽的规范端口表；第一阶段对 `inout` 三态端口显式报错或仅允许顶层 Pad 旁路。 |
| **参数系统** | `parameter`（可被例化 `#(...)` 或 `defparam` 覆盖）与 `localparam`（不可外部覆盖）；支持无类型整数参数、带位宽/符号参数及依赖前序参数的常量表达式。 | 在 Elaboration 阶段完成全部常量求值；建议对老旧且易引发层次歧义的 `defparam` 给出告警或仅在 Elaboration 阶段消解。 |
| **常量系统函数** | **`$clog2(x)`**（`1364-2005` 核心新增：返回 $\lceil \log_2(x) \rceil$，且按规范 `$clog2(0) = 0`, `$clog2(1) = 0`, `$clog2(2) = 1`）以及在常量上下文中调用的纯组合 `function`。 | 必须在 Elaboration 期精确折叠为静态整数位宽或参数值。 |
| **生成块（Generate）** | `if-else` 条件生成、`case` 生成、`for (genvar i = ...)` 循环生成；**注意 `1364-2005` 允许省略外层 `generate ... endgenerate` 关键字**，且每个生成分支建立独立层次作用域（如 `genblk1[0].sub_inst`）。 | 在翻译为 Lean 4 之前先展开生成树（或对规整的参数化 `for-generate` 保留结构化数组映射选项）。 |
| **层次例化** | 命名端口连接 `.port(expr)`（流片主流）与位置端口连接；注意端口连接本质上等价于隐式连续赋值（`input` 端口为 `port_internal = actual_expr`，`output` 端口为 `actual_lhs = port_internal`，遵循标准位宽扩展/截断规则！）。 | 严禁假设实参与形参位宽必然相等——必须对位宽不匹配的端口连接显式插入遵循 `1364-2005` 符号规则的扩展或截断节点！ |

---

## 3. 数据类型、函数与行为级构造支持矩阵

### 3.1 支持的核心可综合构造
1. **线网与变量**：`wire`、`uwire`（`1364-2005` 单驱动线网）、`tri`（仅作单驱动 `wire` 别名时）、`reg`、`integer`（固定 32 位有符号变量）、`genvar`；支持一维向量 `[msb:lsb]` 及多维存储器/寄存器堆数组 `reg [DATA_W-1:0] mem [0:DEPTH-1]`。
2. **连续赋值**：`assign lhs = rhs;` 以及线网声明合并赋值 `wire [7:0] x = rhs;`（支持 LHS 为拼接 `{cout, sum} = a + b`）。
3. **过程块（`always`）**：
   - 组合逻辑：`always @(*)` / `always @*` / 显式完备敏感列表 `always @(a or b)`（若敏感列表不完备，必须报仿真-综合不一致错误！）。
   - 边沿触发同步时序：`always @(posedge clk)`、`always @(negedge clk)`，以及带异步复位的 `always @(posedge clk or negedge rst_n)` / `always @(posedge clk or posedge rst)`。
4. **过程语句**：`begin ... end`（含命名块局部变量声明）、`if ... else`、`case` / `casez` / `casex`（对 `casez`/`casex` 的通配符需按规范静态展开或告警）、**静态可展开有界 `for` 循环**、纯组合无副作用的 `function`（含 `automatic` 函数）。

### 3.2 `strict-rtl` 纯可综合模式下显式拦截（并在 `rtl-debug` / `sim-behavioral` / `blackbox-ip` 扩展模式下分级接管）的非可综合构造
为了保证纯 RTL 核心模型与真实流片硅片门级电路 100% 语义一致，在默认 `strict-rtl` 模式下遇到以下构造必须报错定位（**绝不能无声忽略**）；当开启 [`../../plans.md`](../../plans.md) Phase 7–9 定义的扩展模式时，则按对应分层语义显式转换并记录审计日志：
- **时间与延时控制**：`#delay`、`assign #5 a = b`（若芯片 RTL 中含有用于仿真波形观察的 `#` 单元延时宏，例如 `q <= #1 d`，应在配置开关控制下作为显式剥离项记录日志，默认提示）、事件等待 `@(event)`（非标准过程块头部的内部 `@` 等待）、`wait(...)`。
- **仿真激励与非确定性过程**：`initial` 块（ASIC 流片中寄存器无上电自动初值，必须依赖显式复位信号；若未来兼顾 FPGA 可单独通过配置开关开启 `initial` 初值提取）、`forever`、无静态上界的 `while` / `repeat`、`fork ... join`、`disable` 跨块异步中止。
- **物理与模拟级构造**：`tran` / `nmos` / `pmos` / `cmos` 开关级原语、UDP（`primitive ... endprimitive` 除非显式白名单标准单元库）、`specify ... endspecify`、实数类型 `real` / `realtime` / `time`、层次跨模块强制读写（Hierarchical reference `top.u1.sig = ...`、`force` / `release`、`assign`/`deassign` 过程连续赋值）。
- **带状态或多输出的 `task`**：仅允许无时序控制且可内联为纯状态变换的子程序；默认优先支持纯 `function`。

---

## 4. 推荐的前端五阶段处理流水线

无论是自研前端还是对接 `slang` / `Yosys`，进入 `Verilog -> Lean 4` 映射层之前的数据流必须经过以下归一化阶段：

```text
[1. Preprocessor] 展开 `include / `define / `ifdef / `begin_keywords
       │
       ▼
[2. Parser] 生成符合 IEEE 1364-2005 Annex A 的原始 CST/AST
       │
       ▼
[3. Elaborator] 解析层次例化参数 (#param)、折叠 $clog2 与常量函数、展开 generate 块、归一化端口位宽连接
       │
       ▼
[4. Type & Width Annotator] 严格执行 Section 5.4/5.5 两遍式位宽与有符号性标注，将所有隐式扩展/截断转为显式节点
       │
       ▼
[5. Synthesizability & Race Checker] 校验单驱动无冲突、敏感列表完备、无意外 Latch、=/<= 使用规范、无组合环
```

完成第 5 阶段后得到的**显式带类型确定性 RTL IR**，即可直接无歧义地按 [`../mapping/`](../mapping/AGENTS.md) 规范生成 Lean 4 代码。
