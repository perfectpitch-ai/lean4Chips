# `./cases/real/rtl/` — 开源可综合真实流片级 Verilog-2005 RTL 用例集

本子目录收录了 **10 个** 经开源硬件社区硅片流片（ASIC）或大规模 FPGA 量产验证的可综合 Verilog（`.v`）模块，作为 [`../../../plans.md`](../../../plans.md) Phase 0 的交付基准，供语义底座验证、[`../lean_rtl/`](../lean_rtl/AGENTS.md) 硬件映射与 [`../lean_spec/`](../lean_spec/AGENTS.md) 规格验证使用。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 1. 选型标准、英文对照注释约定与开源溯源

1. **单文件自包含可综合**：任意单个文件 `file.v` 均**不依赖任何外部 `.v` 或 `.vh` 头文件**，单独执行 `iverilog -g2005 -Wall file.v` 均 **0 错误、0 警告**通过编译与 `vvp` Elaboration 校验。
2. **面向 Lean 4 对照的结构化英文注释约定**：在不改动任何原始硬件逻辑与开源许可证的前提下，每个文件的关键声明和语句旁均配有简短的英文标签注释，便于后续与 Lean 4 代码逐块对照：
   - `[Param]` / `[Derived Param]` / `[Enum Constants]`：模块参数、`$clog2` 推导位宽与局部常量；
   - `[Clock]` / `[Input]` / `[Output]`：时钟端口（在 Lean 4 同步周期模型中隐式推进周期）与输入/输出端口束；
   - `[State]` vs `[Comb Wires]` / `[Comb Vars]`：跨周期状态寄存器（对应 Lean 4 `State` 字段）与纯组合中间信号（对应 `let` 绑定）；
   - `[Comb]` / `[Generate]` / `[Seq]`：组合逻辑、编译期生成树与边沿触发时序状态转移逻辑。
3. **上游开源仓库与锁定 Commit**：
   - **`olofk/serv`**（`ISC` 协议，经 Sky130 / GF180 多次真实流片验证的位串行 RISC-V CPU）：`https://github.com/olofk/serv`（Commit: `f200eb2ed7b69ac1c6b8eddd47654522aeee5ce8`）
   - **`alexforencich/verilog-axis`**（`MIT` 协议，工业级 AXI4-Stream 基础组件库）：`https://github.com/alexforencich/verilog-axis`（Commit: `48ff7a7e2ef782cf778d47910cf85835c64b1bce`）
   - **`alexforencich/verilog-uart`**（`MIT` 协议，开源 AXI4-Stream UART 控制器）：`https://github.com/alexforencich/verilog-uart`（Commit: `1b867e53af738e4a8bc7c839ca2f1c07f40382dc`）

---

## 2. 用例清单与特性覆盖矩阵（60–142 行）

| 序号 | 文件名 | 行数 | 开源来源 (License) | 核心电路功能 | 靶向覆盖的 Verilog-2005 / 底座关键特性 |
| :---: | :--- | :---: | :--- | :--- | :--- |
| 1 | [`serv_aligner.v`](./serv_aligner.v) | 60 | `serv` (ISC) | RISC-V 32/16 位压缩指令总线对齐器 | 半字缓存寄存器（未复位 FF）、双时序块协同、32 位无符号加法 `adr + 32'b100`、半字拼接 `{rdt[15:0], lower_hw}` |
| 2 | [`sync_reset.v`](./sync_reset.v) | 64 | `verilog-axis` (MIT) | `N` 级异步复位同步释放链 | `parameter N`、异步高有效复位 `always @(posedge clk or posedge rst)`、位拼接移位、综合属性 `(* srl_style = ... *)` |
| 3 | [`serv_alu.v`](./serv_alu.v) | 83 | `serv` (ISC) | RISC-V 位串行算术逻辑单元 (ALU) | **拼接左值带进位加法** `assign {add_cy, result_add} = ...`、有符号/无符号小于与相等比较、布尔逻辑复用、`generate if (W > 1)`、局部单比特非阻塞覆写 |
| 4 | [`priority_encoder.v`](./priority_encoder.v) | 97 | `verilog-axis` (MIT) | 纯组合参数化树形优先级编码器 | **纯组合模块**、`$clog2(WIDTH)`、常量幂运算 `2**LEVELS`、二维线网数组、双层嵌套 `generate for` + `if`、动态移位译码 `1 << enc` |
| 5 | [`uart_tx.v`](./uart_tx.v) | 107 | `verilog-uart` (MIT) | 参数化 UART 串口发送器 | 控制状态机 + 波特率预分频计数器 `(prescale << 3) - 1`、Ready/Valid 握手、**拼接左值非阻塞移位** `{data_reg, txd_reg} <= {1'b0, data_reg}` |
| 6 | [`serv_bufreg.v`](./serv_bufreg.v) | 108 | `serv` (ISC) | 访存地址计算与移位缓冲寄存器 | 多分支 `generate if (W == 1) ... else if (W == 4)` 块内局部 `reg` 作用域、**动态索引部分选择 `+:`**（`muxdata[... +: W]`）、分段非阻塞赋值 |
| 7 | [`axis_frame_len.v`](./axis_frame_len.v) | 109 | `verilog-axis` (MIT) | AXI4-Stream 数据帧长度统计器 | 标准双进程写法（`always @*` + `always @(posedge clk)`）、**组合块内静态 `for` 循环与顺序阻塞赋值 `=` 累加**、参数算术推导 |
| 8 | [`uart_rx.v`](./uart_rx.v) | 134 | `verilog-uart` (MIT) | 参数化 UART 串口接收器 | 半周期过采样起始位对齐、右移串并转换、`frame_error`（帧错误）与 `overrun_error`（溢出错误）状态检测 |
| 9 | [`serv_csr.v`](./serv_csr.v) | 141 | `serv` (ISC) | RISC-V 机器态 CSR 控制状态寄存器组 | `mstatus`/`mie`/`mcause` 中断异常状态转移、`localparam` 枚举常量、字符串参数比较 `RESET_STRATEGY != "NONE"`、**显式四态 `{W{1'bx}}` Don't-Care 赋值** |
| 10 | [`axis_crosspoint.v`](./axis_crosspoint.v) | 142 | `verilog-axis` (MIT) | `S × M` 参数化交叉路由矩阵 | `$clog2(S_COUNT)`、时序块 `for` 循环内 **LHS 与 RHS 双向嵌套动态 `+:` 切片**（测试动态位切片与位掩码更新的高压用例） |

---

## 3. 本机快速校验命令

```bash
for f in ./cases/real/rtl/*.v; do
  ~/.local/bin/iverilog -g2005 -Wall -o /tmp/test.vvp "$f" && ~/.local/bin/vvp -N /tmp/test.vvp >/dev/null
done && rm -f /tmp/test.vvp
```
