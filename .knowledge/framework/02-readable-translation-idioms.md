# 高可读 Verilog → Lean 4 翻译范式与真实开源 RTL 避坑指南

本文档提炼自 `cases/lean/ModuleCases/`（自顶向下 `Module` 全栈对译）与 `cases/lean_ref/GoldenCases/`（参考状态机对照模型）中 10 个开源流片级 RTL 模块的对译与验证实践，规定了翻译器输出高可读 Lean 4 代码的**标准书写约定**及**真实硬件语义避坑准则**。

---

## 0. 自顶向下 `Module` 模块级标准骨架（翻译器目标输出形态）

每个 Verilog `module ... endmodule` 统一翻译为一个 **`Module InPorts OutPorts`** 实例，严格自顶向下调用 `Logic` → `Signal` → `Basic`：
1. **端口信号束保持原名与线网/寄存器身份**：输入端口字段统一声明为 `wire w s`，输出端口按 Verilog 声明严格区分 `output wire [W-1:0] y`（`y : wire W`）与 `output reg q`（`q : reg 1`，如 `serv_csr.v` 中的 `o_new_irq : reg 1`）。
2. **私有 `reg` 完全封装于 `Module.mk` 闭包内**：模块内部的 `reg` 通过 `always_posedge` / `always_posedge_rst` 构造，绝不外泄到模块公共类型签名中。这使得 `generate if (W == 1) ... else if (W == 4)` 分支内声明局部 `reg` 的参数化模块（如 `serv_bufreg.v`）能够统一封装为**单个参数化 `Module (BufregIn W) (BufregOut W)`**！
3. **复杂时序块提取具名 `@[simp]` 步进核**：当 `always @(posedge clk)` 涉及多个寄存器与复杂分支时，先提取具名单拍步进函数 `@[simp] def fooSeqNext (inp : FooIn) (t : Nat) (st : FooRegs) : FooRegs`，再在 `Module.mk` 内调用 `let regs := always_posedge (fooSeqNext inp) init`，既保持模块主体清晰可读，又便于任意周期 $t$ 的时序展开与归纳证明。
4. **内部组合网络与子模块层次例化**：连续赋值一律通过 `assign W S fun t => ...` 构造 `wire W S`；`always @*` 块通过 `always_star`（内部配合 `vfor` / `vif` / `vcasez`）构造组合输出；子模块例化一律通过 `Module.instantiate "u_inst" child_mod { port := portWire W S sig }` 连接（参见 `UartLoopback.lean`）。

---

## 1. 保持代码工整对照的语法映射约定

所有生成的 Lean 4 模块统一打开 `import Verilog05.Prelude` 与 `open Verilog05`，优先使用 `Verilog05.Syntax` 提供的 `scoped` 原生风格记号，使翻译前后的表达式结构保持 1:1 视觉同构：

| Verilog-2005 源码写法 | `Verilog05` 高可读对译写法 | 说明 |
| :--- | :--- | :--- |
| `wire [31:0] x; reg [7:0] r;` | `wire 32` / `reg 8`（或结构体字段 `VVal .unsigned 32`） | 信号级保留原名；模块端口/状态聚合成具名 `structure` |
| `c ? a : b` | `c ?ᵥ a : b`（多变量元组/结构体状态合并用 `vif c a b`） | 右结合，底层均为四态精确 `MuxMergeable.mux4` |
| `x[31:16]` | `x⟦31 : 16⟧` | 按 Verilog 降序高低位书写，结果恒为 `.unsigned` |
| `x[1]`（常量位） / `x[idx]`（变量位） | `x⟦1⟧` / `x.bit idx` | 越界或动态索引含 `'bx` 时自动返回 `1'bx` |
| `x[base +: W]` / `x[base -: W]` | `x⟦base +: W⟧` / `x⟦base -: W⟧` | 动态升/降序部分选择，纯 `BitVec` 实现 |
| `{a, b}` / `{W{bit}}` | `a ++ b` / `repBit W bit` | 拼接与 1-bit 复制结果恒为 `.unsigned` |
| `assign {cy, sum} = rhs;` | `let (cy, sum) := VVal.splitHiLo 1 W rhs` | 左值拼接解构赋值 |
| `old[hi:lo] = rhs` / `old[k] = b` | `VVal.updateHiLo hi lo old rhs` / `VVal.updateBit k old b` | 静态局部区间或单比特覆写 |
| `old[base +: W] = rhs` | `VVal.updatePlusSlice W old base rhs` | 动态 `+:` 左值局部区间覆写 |
| `==, !=, ===, !==, <, <=, >, >=` | `==ᵥ, !=ᵥ, ===ᵥ, !==ᵥ, <ᵥ, <=ᵥ, >ᵥ, >=ᵥ` | 自动按 `maxW` 与 `combineSign` 对齐操作数，返回 1-bit |
| `!, &&, \|\|, &, \|, ^`（一元归约） | `!ᵥ, &&ᵥ, \|\|ᵥ, &ᵥ, \|ᵥ, ^ᵥ` | 与按位运算 `~~~, &&&, \|\|\|, ^^^` 清晰区分 |
| `<<, >>, >>>` | `<<ᵥ, >>ᵥ, >>>ᵥ` | 支持左右异构位宽；`>>>ᵥ` 仅在左端 `.signed` 时算术右移 |

---

## 2. 六大真实 RTL 翻译高危陷阱与标准解法（黄金测例实证）

### 陷阱 1：多操作数加法的左值上下文位宽传播（实证于 `serv_alu.v`、`serv_bufreg.v`）
- **Verilog 源码**：`assign {add_cy, result_add} = i_rs1 + add_b + add_cy_r;`（其中右端三个变量均为 `W` 位，左端拼接总宽 `W + 1` 位）。
- **错误译法**：先按 `W` 位计算 `i_rs1 + add_b` 再零扩展到 `W + 1` 位加 `add_cy_r`（导致首步加法进位被提前截断丢失！）。
- **标准译法**：按 IEEE 1364-2005 表 5-22，赋值左端位宽 `1 + W` 会向下传播至整个上下文加法树。必须使用 `VVal.add3Ctx i_rs1 add_b add_cy_r (1 + W)`（或先统一 `resizeInCtx` 至最大上下文位宽再相加），配合 `VVal.splitHiLo 1 W` 解构。

### 陷阱 2：移位算子在更宽左值上下文中的高位保留（实证于 `uart_tx.v`、`uart_rx.v`）
- **Verilog 源码**：`prescale_reg <= (prescale << 3) - 1;`（其中 `prescale` 为 16 位输入，`prescale_reg` 为 19 位寄存器）。
- **错误译法**：先在 16 位宽度下求 `prescale << 3`（高 3 位直接溢出被截断！），再零扩展到 19 位减 `1`。
- **标准译法**：移位运算符的左操作数是**上下文决定位宽（Context-Determined）**的！必须先将 `prescale` 扩展至上下文位宽（`VVal.assignTo 19 .unsigned inp.prescale`），再执行 `<<ᵥ 3`。

### 陷阱 3：窄位宽选择器乘以 `parameter` 常量的位宽截断（实证于 `axis_crosspoint.v`）
- **Verilog 源码**：`s_axis_tdata_reg[select_reg[i*2 +: 2] * DATA_WIDTH +: DATA_WIDTH]`（其中 `select_reg[...]` 为 2-bit，`DATA_WIDTH = 8` 为 32-bit `parameter`）。
- **错误译法**：把 `8` 转成 2-bit 与 `sel_i` 同宽相乘（`8 mod 4 = 0`，所有通道偏移坍缩为 `0`！）。
- **标准译法**：Verilog `parameter` 整数默认宽度为 32 位，乘法在 `max(2, 32) = 32` 位上下文求值：`VVal.mulCtx sel_i (VVal.ofInt 32 .signed DATA_WIDTH) 32`。

### 陷阱 4：同一 `always @(posedge clk)` 块内多条非阻塞赋值（`<=`）的旧值读取（实证于 `uart_tx.v`、`uart_rx.v`）
- **Verilog 源码**：
  ```verilog
  s_axis_tready_reg <= 1;
  if (s_axis_tvalid)
      s_axis_tready_reg <= !s_axis_tready_reg;
  ```
- **标准译法**：非阻塞赋值右端读取的永远是**当拍时钟沿前的旧状态 `s.s_axis_tready_reg`**（绝不是上一行刚排队的 `1`！），后执行的 `<=` 仅覆盖下一拍目标寄存器槽位。

### 陷阱 5：无复位寄存器的上电 `'bx` 四态自清零（实证于 `serv_bufreg.v`）
- **Verilog 源码**：`c_r` 无复位引脚（上电初态为 `'bx`），靠 `c_r <= 0; c_r[0] <= c & i_en;` 在 `i_en = 0` 空闲拍完成清零。
- **标准译法**：必须保持四态按位与的精确控制吸收律 `1'bx & 1'b0 = 1'b0`（绝不可简化为朴素全表达式 X 传染），从而使 `HasInitX` 的全 `'bx` 初态与 `iverilog` 及真实硅片门级网表一致地实现自清零。

### 陷阱 6：异步复位同步释放移位链的真实时钟沿延迟（实证于 `sync_reset.v`）
- **硬件规律**：对于 `N` 级同步器，若第 `t` 拍 `rst t = 1` 且第 `t + 1` 拍起 `rst = 0`，由于 `t → t + 1` 上升沿采样到的仍是 `rst t = 1`，随后还需经历完整的 `N` 个 `rst = 0` 上升沿，输出 `out` 在 `t + 1 .. t + N` 共 `N` 拍内保持 `1`，并在第 `t + N + 1` 拍精确变为 `0`。
