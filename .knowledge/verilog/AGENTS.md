# `.knowledge/verilog/` — Verilog-2005 源语言规范查询与知识内核

本子目录负责维护 **Verilog / SystemVerilog 官方规范与开源语法查询入口**，并提炼 `IEEE Std 1364-2005` + `IEEE Std 1364.1-2002` 中对形式化语义底座与翻译器开发最关键的语法边界和求值语义。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 1. 源语言标准选型与官方/开源规范查询指南

### 1.1 起步基准选型（为何锚定 `Verilog-2005`）
项目终极目标是支持可流片芯片的 `.v` 与 `.sv` RTL 形式化验证；起步阶段率先锚定 **`IEEE Std 1364-2005` 可综合同步 RTL 子集**：
- **零额外负担且消除歧义**：`1364-2005` 100% 向下兼容 `1364-2001`，修正了 `2001` 在 `generate` 作用域和有符号/无符号混合位宽扩展上的标准漏洞；
- **覆盖流片高频特性**：原生包含流片参数化 IP 必备的 `$clog2`、可选外层 `generate` 关键字、单驱动线网 `uwire` 与 `` `begin_keywords ``；
- **无缝衔接 `.sv`**：作为独立 Verilog 的终版被原封不动并入 `IEEE 1800`（SystemVerilog），且与开源工具链（`sv2v`、ANTLR `grammars-v4`、`Yosys`）的目标基准完全一致。

### 1.2 官方 IEEE 语言参考手册（LRM）链接
1. **IEEE Std 1364-2005（当前核心语法与求值语义基准）**
   - *IEEE Standard for Verilog Hardware Description Language*（Annex A 含完整形式化 BNF；Section 5 规定位宽与有符号求值；Section 11 规定分层事件调度）：https://ieeexplore.ieee.org/document/1620600
2. **IEEE Std 1364.1-2002 / IEC 62142（可综合 RTL 子集裁剪基准）**
   - *IEEE Standard for Verilog Register Transfer Level Synthesis*（定义可综合子集与组合逻辑、触发器、锁存器推导规则）：https://standards.ieee.org/ieee/1364.1/3178/
3. **IEEE Std 1800-2023（现行 SystemVerilog 标准，已完整吸收 1364-2005，后续 `.sv` 扩展基准）**
   - 通过 Accellera 赞助的 **IEEE GET Program** 可免费下载官方完整 PDF：
     - 免费下载入口：https://ieeexplore.ieee.org/browse/standards/get-program/page
     - 标准概览页：https://standards.ieee.org/ieee/1800/7048/

### 1.3 机器可读形式化语法与开源前端参考
- **ANTLR4 官方语法库**（含面向 `1364-2005` 的 `VerilogPreParser.g4` / `VerilogLexer.g4` / `VerilogParser.g4` 及 `systemverilog/`）：https://github.com/antlr/grammars-v4/tree/master/verilog
- **Tree-sitter Verilog 语法**：https://github.com/tree-sitter/tree-sitter-verilog
- **`slang`**（高合规度 IEEE 1800 开源预处理器、解析器与 Elaborator）：https://github.com/MikePopoloski/slang
- **`sv2v`**（SystemVerilog → 纯 `IEEE 1364-2005` 降级工具）：https://github.com/zachjs/sv2v
- **`Yosys`**（开源综合与 Verilog-2005 前端 / RTLIL 网表参考）：https://github.com/YosysHQ/yosys

---

## 2. 目录内知识文档索引

1. [`01-synthesizable-rtl-subset.md`](./01-synthesizable-rtl-subset.md) — **可流片可综合 RTL 子集边界与 Elaboration 流水线**
   - 明确必须支持的可综合语法结构、显式报错拦截的非 RTL 仿真特性，以及从宏预处理到参数/生成块展开的五阶段前端流水线。
2. [`02-types-bitwidth-and-signedness.md`](./02-types-bitwidth-and-signedness.md) — **数据类型、精确位宽与有符号性传播法则（核心必读）**
   - 完整提炼 `IEEE 1364-2005` Section 5.4 & 5.5（含 Table 5-22）：自决定与上下文决定表达式分类、无符号传染律、赋值 LHS 对 RHS 位宽（影响）与符号性（不影响）的不对称规则、`+:`/`-:` 切片及 `>>` vs `>>>` 边界陷阱。
3. [`03-scheduling-and-rtl-semantics.md`](./03-scheduling-and-rtl-semantics.md) — **事件调度模型向确定性同步 RTL 语义的收敛条件**
   - 解析分层事件队列（Active / NBA），给出阻塞赋值 `=` 与非阻塞赋值 `<=` 等价规约为纯状态转移函数的静态判据，以及 Latch 推导、`case`/`casez`/`casex` 和四值逻辑（`0/1/X/Z`）的形式化健全性边界。

## 3. 子目录与维护说明

当前目录下无更深层子目录。若后续对支持子集范围进行了裁剪变更或新增子目录，必须同步更新本 `AGENTS.md`（新增子目录须建立下级 `AGENTS.md`）。
