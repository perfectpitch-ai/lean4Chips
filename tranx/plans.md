# `tranx/plans.md` — PPTV2L 翻译器本体深度调研与架构实施计划

> **定位与目标**：在 `Verilog05` Lean 4 四态语义底座（[`../basic/Verilog05/`](../basic/Verilog05/)）、10 个真实流片级开源测例（[`../cases/real/rtl/`](../cases/real/rtl/) 与自顶向下 `Module` 版 [`../cases/real/lean_rtl/`](../cases/real/lean_rtl/)）、极简 `Lean-RTL / Lean-SPEC` 分离打样集（[`../cases/minimal/`](../cases/minimal/)）以及 9 组全语法与非可综合/黑箱压力测试（[`../cases/syntax_tests/`](../cases/syntax_tests/)）已全部落盘并通过形式化证明与 `iverilog` 联合仿真核验的基础上，结合全局计划 [`../plans.md`](../plans.md) 第二阶段（Phase 7–11）的新增需求，制定**支持“纯可综合 RTL + 调试断言代码 + 不可综合仿真/Testbench 代码 + 黑箱 IP 模块（仅仿真版或完全无源码）”的多模式自动化翻译器本体（`tranx`）**技术路线、选型依据与分阶段实施计划。
>
> **终极愿景锚点**：面向**可流片芯片级全工程源码树（同时覆盖 `.v` Verilog-2005 与未来的 `.sv` SystemVerilog，兼容仿真/调试配套代码与第三方黑箱硬核 IP）**，做到**语义零失真（四态精确）、纯核零污染（分层模式隔离）、译后代码工整可读、自动差分校验闭环、且直接对接 `v05_decide` 与模块化组合归纳证明**。

---

## 一、 现有开源项目、编译器前端与学术工作深度调研

### 1.1 平级参考仓库 `~/sparkle`（`Verilean/sparkle` v0.2.2）源码级剖析

我们已将 `https://github.com/Verilean/sparkle.git` 克隆至平级目录 `/home/shuchang/sparkle` 并对其核心模块进行了源码级审阅。`sparkle` 主打正向 **Lean 4 DSL → SystemVerilog**，同时在 `Tools/SVParser/` 下内置了一套实验性的反向 **SV → Sparkle IR → Lean / C++ JIT** 工具链。

#### （A）`sparkle` 值得我们借鉴的四大设计亮点
1. **周期索引流语义与时钟域类型标签（`Sparkle/Core/Signal.lean` & `Domain.lean`）**：
   其底层 `Stream α := Nat → α` 与我们的 `Verilog05.Signal` 完全不谋而合；此外其 `Signal (dom : DomainConfig) α` 在类型层附加时钟域标签以静态阻止跨时钟域（CDC）误混连，非常适合作为我们未来扩展多时钟域 SystemVerilog 时的参考。
2. **显式拒绝不可证结构的“核验综合”哲学（`SparkleProof` / `#ved_u1`）**：
   `#ved_u1` 在无法构造内核级等价证明时明确报错拒绝（`REFUSED`）而非静默猜测。这一“**宁可显式报不支持并定位源码行号，也绝不静默输出错误语义模型**”的铁律必须成为 `PPTV2L` 流片级翻译器的第一准则。
3. **C++ JIT 共享库动态编译仿真加速（`Sparkle/Core/JIT.lean`）**：
   对像 122 寄存器 RV32IMA SoC 这样的大规模设计，纯 Lean 解释执行约 `5K cyc/s`，而编译为无锁 C++ 动态库经 `dlopen` 加载可达 `13M cyc/s`（甚至略快于单线程 Verilator）。这为我们后续在百万拍大规模芯片级差分回归时提供了极佳的性能优化参考。
4. **基于 `bv_decide` 的锥体等价校验（`Tools/SVParser/VerifyEmit.lean` & `DslEmit.lean`）**：
   按每个寄存器下一状态锥（Next-state cone）与每个输出端口锥自动切片生成 `bv_decide` 子引理，避免整模块大目标一次性塞入 SAT 导致超时。

#### （B）`sparkle`（特别是其 `Tools/SVParser/`）对我们项目的五大根本局限（源码实证）
直接审阅 `/home/shuchang/sparkle/Tools/SVParser/{AST,Lower,Verify,DslEmit}.lean` 可见，其反向解析器无法直接满足我们的流片级 RTL 验证需求：
1. **纯二值模型，丢弃全部四态 `{x, z}` 信息**：
   在 `Tools/SVParser/Lower.lean:162-164` 中，凡非 `casez` 分支内的 `? / x / z` 掩码均被直接丢弃并当作 `0` 处理；在 `AST.lean:132` 中未初始化寄存器默认初值为 `0`。而在我们刚验证的 `serv_bufreg.v`（无复位 `c_r` 依赖 `1'bx & 1'b0 = 1'b0` 自清零）和 `serv_csr.v`（显式 `{W{1'bx}}` 不可达分支）中，将 `'bx` 当作 `0` 会直接掩盖流片级未复位寄存器与 X-optimism 致命缺陷！
2. **启发式近似位宽与符号推导，违反 IEEE 1364-2005 上下文传染精确规则**：
   `Lower.lean:69-74` 的 `isSignedRef` 仅检查顶层标识符是否声明 `signed`，将含算术子表达式统一退化为无符号；`Verify.lean:135-147` 的 `fixConstWidths` 采用启发式把 32 位常数替换成目标宽度，未知宽度默认回退到 `32`。我们在黄金测例中实测证明：这种近似在 `assign {cy, sum} = a + b + c`（`serv_alu`）、`prescale_reg <= (prescale << 3) - 1`（`uart_tx`）和 `sel_2bit * DATA_WIDTH`（`axis_crosspoint`）三类常见流片代码上会产生**静默位宽截断错误**。
3. **手写递归下降 Parser 覆盖度受限且存在名字启发式硬编码**：
   `AST.lean:150` 设有 `skippedAlways` 跳过无法解析的 `always` 块；`Lower.lean:186-198` 甚至通过变量名是否叫 `"mem"`, `"regs"`, `"cpuregs"`（`arrayNameHeuristic`）猜测数组与标量；不支持完整的 `` `include `` / `` `ifdef `` 宏预处理、任意多层嵌套 `generate for`（如 `priority_encoder.v`）与跨模块 `defparam`。
4. **全量内联 `wire`（`inlineAssigns`）导致译后代码丧失可读性与表达式树爆炸**：
   `Verify.lean:78-89` 将所有中间 `assign` 线网递归内联进寄存器更新表达式，既丢失了工程师精心命名的中间控制信号，又在多级树状电路（如 3 层优先级编码器、多路 ALU）上造成指数级表达式膨胀。
5. **反编译生成名称混杂（`DslEmit.lean:31-36`）**：
   产出的代码充斥 `_gen_*`、`_tmp_*` 合成标识符，且 `v1` 仅支持单模块、单输出、无子模块与无存储器。

> **对 `~/sparkle` 的总体评估结论**：**中等偏高参考价值（主要在验证自动化分层与仿真加速思想），但绝不可照搬其 `SVParser` 前端与二值 IR**。保留 `~/sparkle` 在平级目录作为定理粒度切分（Cone slicing）与未来 C++ FFI 高速仿真器的对照标本非常有价值。

---

### 1.2 国内外同类与相关代表性工作横向评估

| 项目 / 论文 / 工具 | 方向与核心机制 | 核心优势 | 面向 PPTV2L 目标的主要短板 |
| :--- | :--- | :--- | :--- |
| **`Rtl2lean`**<br>*(Lyu et al., 中科院计算所, arXiv:2607.16855)* | 自动将 SV RTL 翻译为可执行 Lean 4 状态机模型，并自动生成“组合层 → 时序块层 → 单步转移层 → 可达性/不变式层”**四层定理框架**供证明与引理复用。 | **四层分层引理生成架构**极具实战价值：避免让证明器或智能体直接硬啃端到端大定理，大幅提高跨属性引理复用率。 | 侧重二值 `BitVec` 功能状态机建模与自动化定理搜索，对四态 X 传播、可读源码同构对照及精确上下文位宽边界着墨较少。 |
| **`VerilLean` / `VerilRocq`**<br>*(`verilog-proof`)* & **HOL4 Verilog / `Lutsig`**<br>*(Lööw & Myreen)* | 在定理证明器（Lean / Rocq / HOL4）内部深嵌入（Deep Embedding）一套 Verilog 子集 AST 与操作语义，通过证明伴随式翻译导出浅嵌入函数。 | 理论上拥有最高的翻译器自证健全性（Proof-producing translation）。 | 深嵌入完整 IEEE 1364/1800 语法与求值器开发周期极长，且生成的浅嵌入代码往往携带厚重的环境查找包装，**人类可读性较差**，也不利于 `bv_decide` 直接位爆破。 |
| **`Yosys` (`read_verilog` / RTLIL / JSON)** | 开源逻辑综合工业标杆，将 Verilog 解析并经 `proc` / `opt` 降级为门级或字级 RTLIL 网表单元（`$add`, `$mux`, `$pmux`, `$dff`）。 | 语法兼容性较强，擅长综合优化与网表级等价性检查（SEC）。 | **致命可读性破坏**：`proc` 会把工整的 `if/else`、`case` 和 `for` 拆碎为大量 `$procmux$42`、`$0\cnt[3:0]` 匿名网表节点；同时综合遍经常按 X-don't-care 优化掉四态行为。仅适合做**辅助等价性旁路校验**，不适合做主翻译前端。 |
| **`MikePopoloski/slang` (`pyslang`)** | 现代 C++20 编写、MIT 开源的全标准 **Verilog-2005 & SystemVerilog (IEEE 1800-2017/2023)** 编译器前端，提供官方 Python 绑定 `pyslang` 与 `--ast-json` 导出。 | **工业级“SV 界的 Clang”**：完整实现预处理器（`` `include ``/`` `define ``/`` `ifdef ``）、完整 `parameter`/`$clog2`/`generate` 展开、**100% 符合 IEEE 标准的上下文决定位宽与符号推导**，同时完整保留原始源码 AST 结构与行列号！ | 它只负责前端解析、类型检查与 Elaboration，不包含过程块 SSA 纯函数化与 Lean 4 后端（这恰恰是我们 `tranx` 核心发力的地方）。 |
| **LLVM `CIRCT` (`circt-verilog` + `moore` 方言)** | 基于 `slang` 作为前端，先将 Elaborated AST 导入高阶保结构四态方言 `moore`（区分四态 `moore.ln` 与二值 `moore.in`），再降级至 `hw` / `comb` / `seq` 核心硬件方言。 | 验证了 **`slang` 前端 → 四态保结构高阶 IR → 确定性状态转移核心层** 是当今工业界处理 Verilog + SystemVerilog 最优雅、最可扩展的编译器架构！ | 引入整套 LLVM/MLIR C++ 编译栈过于笨重，且 `hw/comb/seq` 降级后会拆散部分高阶结构；我们在轻量级 Python/Lean 流水线中吸收其两级 IR 思想更为敏捷高效。 |

---

## 二、 PPTV2L 翻译器总体架构设计与选型依据

基于上述调研证据与我们在 10 个黄金开源测例上的第一手验证经验，我们确定采用 **“工业级标准前端 `slang/pyslang` + 双层保结构四态中间表示（`V2L-HIR` → `V2L-SIR`）+ 高可读 `Verilog05` Lean 4 代码与分层定理骨架生成器 + 自动化 `iverilog` 差分仿真闭环”** 的四段式架构：

```
  原始芯片工程 (.v / 未来 .sv：含可综合 RTL、调试打印/断言、Testbench/行为仿真模型、无源码/仅仿真版黑箱 IP)
        │
        ▼  [Stage 1: 全标准前端解析与 Elaboration — 基于 slang / pyslang]
  Elaborated Typed AST (完整支持宏开关 `-DSIM`/`-DSYNTHESIS`、精确 IEEE 上下文位宽/符号标注、系统任务 `$display/$stop/$readmemh`、
                        `#delay`/事件控制、`initial`/`task`、`specify`、UDP 原语与空壳黑箱模块解析，保留完整源行列号)
        │
        ▼  [Stage 2: 四模式语法分级路由与高阶四态 IR 提取 — mode_classifier + V2L-HIR]
  按 `--mode={strict-rtl, rtl-debug, sim-behavioral, blackbox-ip}` 对每个模块与语句做四级语义分流：
  • Tier 1 (Pure RTL)     : 保留原名 wire/reg、表达式层级、if/case/casez、有界 for 与 generate；检测真组合环与意外 Latch
  • Tier 2 (Debug/Assert) : 提取 `$display/$write/$time`、`$stop/$finish`、`translate_off` 检查与跨模块只读层次探针
  • Tier 3 (Sim/TB)       : 处理 `#1` NBA 延时剥离、`specify` 消解、`initial`+`$readmemh` 初态、多拍 `@/wait/repeat/task` 与 `force/release`
  • Tier 4 (Black-Box IP) : 识别空壳 Stub / `(* blackbox *)` / `--blackbox` 指定硬核，或仅提供不可综合行为级仿真 `.v` 的第三方 IP
        │
        ▼  [Stage 3: 纯函数化 SSA 规约、侧通道剥离与黑箱契约绑定 — V2L-SIR]
  • 核心 RTL 通路：`assign` + `always @*` 拓扑排序与 `MuxMergeable` SSA 化；`always @(posedge clk ...)` 聚合为 `always_posedge*` / `RegMem`；
                   层次例化自顶向下生成 `Module.instantiate` + `portWire`（含 Moore 反馈环解耦）；
  • 调试与断言侧通道（`Verilog05.Debug`）：日志语句转为纯数据流 `DebugTrace`，`$stop`/错误陷阱升格为虚拟断言信号 `__stop_req`；
  • 仿真与激励降级（`Verilog05.Sim`）：多拍过程激励转为周期状态机（Cycle-FSM）或亚周期网格（`TickSignal`），按 `--init-semantics` 绑定初态；
  • 黑箱 IP 双轨处理（`Verilog05.BlackBox`）：无源码 IP 绑定 `BlackBoxContract`（`assumeEnv` 调用义务 + 全称量化 `ip_out` + `'bx` 仿真回退）；
                   仅提供仿真版 `.v` 的 IP 编译为可执行 `SimModule` 并配对生成契约符合性核验与顶层组合抽象接口。
        │
        ├──────────────────────────────────────────────────────────┐
        ▼  [Stage 4A: 四文件并行契约与高可读 RTL 代码生成]          ▼  [Stage 4B: Virtual Spec 壳与稳态锁定 Proof 外壳生成]
  `lean_ports/<Mod>_Ports.lean` + `lean_rtl/<Mod>_Rtl.lean`  `lean_spec/<Mod>_Spec.lean` + `lean_proof/<Mod>_Proof.lean`
  • `<Mod>_Ports` 提取唯一 `Params / InputPorts / OutputPorts`• `<Mod>_Spec` 输出 `valid_params / assume_env / spec` 填空壳
  • `<Mod>_Rtl` 输出纯硬件 `def rtl` (+ 可选 `<Mod>Debug`)    • `<Mod>_Proof` 焊死 `env_realizable` 与 `satisfies_spec` 签名
  • 黑箱 IP 输出 `blackBoxStubModule` 空壳仿真桩             • `[PROOF_START..END]` 先跑 `v05_decide` 试探，未过交 LLM + `theorems/`
```

### 为什么这样设计？（五大核心决策依据）

1. **为什么用 `slang` / `pyslang` 做前端，而不是自己手写 Verilog Parser 或用 Yosys？**
   - **避免重造轮子与长尾语法泥潭**：Verilog-2005 与 SystemVerilog 的预处理器、两遍式上下文位宽/符号传染（IEEE 1364 Sec 5.4/5.5）和 `generate` 作用域规则极其繁琐。`slang` 已经以工业级质量 100% 实现了这些规范（被 LLVM CIRCT 官方采用），并可通过 `pyslang` 在我们现有的 `miniconda3/envs/pptv2l` Python 3.10 环境中直接以库方式调用（亦可编译原生 `slang --ast-json` CLI）。
   - **原生通吃“不可综合仿真语法 + 调试系统任务 + 黑箱仿真模型”**：Yosys 作为逻辑综合器，遇到 Testbench 多拍 `#delay` / `wait` 激励、`$display` / `$monitor`、`specify ... endspecify`、`force` / `release` 或复杂的 Foundry SRAM 行为级仿真模型会直接报错或破坏语义；而 `slang` 实现了**全套 IEEE 1364 / 1800 语言标准（覆盖综合子集 + 完整仿真验证子集）**，使我们无需为仿真代码、调试代码和黑箱仿真 IP 另起炉灶维护第二套前端！
   - **天然打通 `.v → .sv`（含 SVA 断言）演进路线**：`slang` 同时原生支持 IEEE 1364-2005（`.v`）和 IEEE 1800-2017/2023（`.sv`，包括 `logic`、`always_comb`、`always_ff`、`typedef enum`、`struct packed`、`interface` 及 SVA `assert/assume property`），未来升级支持 `.sv` 时**无需更换前端**！
   - **完美保留人类可读性**：不同于 Yosys 会把代码打碎成匿名门级网表，`slang` 的 Elaborated AST 完整保留了每一个源码级 `if/else`、`case`、`for`、具名 `wire`、参数表达式与原始行列号，使我们生成出的 Lean 4 代码能像 `ModuleCases/*.lean` 与 `SyntaxTests/*.lean` 一样与原 `.v` 逐句工整对照。

2. **为什么翻译器主体用 Python（`pptv2l` 环境）编排，而把语义核与证明策略留在 Lean 4（`Verilog05`）？**
   - 前端 AST 遍历、依赖图拓扑排序（Tarjan SCC 组合环检测）、SSA 变量版本化、源码注释对齐排版以及调用 `iverilog` / `vvp` 生成差分测试向量，在 Python 3.10（配合 `pyslang`、`jinja2`/AST Pretty-Printer、`pytest`）中开发迭代效率极高、调试极其直观；
   - 而**形式化可信基（TCB）的最终裁判权**仍在 Lean 4 内核与我们已经过严格证明的 `Verilog05` 语义库手中：生成的每一份 `.lean` 文件都必须通过 `lake build` 类型检查、与 `iverilog` 的编译期 `#guard`/`decide` 逐拍比对，以及 `v05_decide` 内核证书校验！

3. **如何在自动化翻译中保留“近乎手写级”的 Lean 4 可读性？**
   - **绝不盲目内联具名 `wire`**：凡源码中显式声明的 `wire` / 局部信号，在拓扑排序后一律生成同名 `let <wire_name> : VVal ... := ...`，并附上 `-- 对照 [L42]: assign ...` 溯源注释；
   - **保留高阶运算与切片语法**：直接映射到 `Verilog05.Syntax` 的 `c ?ᵥ t : f`、`x⟦hi : lo⟧`、`x⟦k⟧`、`x⟦base +: w⟧`、`==ᵥ`、`&&ᵥ`、`repBit`、`VVal.splitHiLo`；
   - **结构化保留有界循环**：当过程块 `for` 循环边界为编译期常数且无跨迭代复杂提前跳出时，优先生成 `vfor count init fun (i : integer) acc => ...` 而非在文本层硬展开成几百行重复代码（把展开工作交给 Lean 的 `simp` / `v05_decide`！）；当用户开启 `--unroll-loops` 或 `generate` 分支改变状态结构体类型（如 `serv_bufreg` 的 `W=1` vs `W=4`）时，则由 Elaboration 精确特化展开。

4. **如何保证翻译器自身没有翻错，且生成的证明真正可信？（三重健全性与信任边界防线，吸收 `arXiv:2612.19369v1` 审计准则）**
   - **第一道防线（自动化四态差分联合仿真 + 二值全输入 LRAT 等价证书核验，弥合 `/T → /A` 边界）**：
     - *四态轨迹抽样门禁*：每次翻译 `M.v → M.lean` 时，自动生成含上电 `'bx`、异步/同步复位、边界翻转激励，与 `iverilog -g2005` 的黄金响应在 `M_CoSim.lean` 中通过 `#guard` 逐拍比对；
     - *二值全输入穷举证书门禁（Certifying CEC Bypass）*：在二值工作域下，将原始 `.v` 与译后 Lean 单拍转移/输出网表构建组合等价 Miter，调用 SAT 求解器导出 **LRAT 证明证书**并在 Lean 内核验（数万门电路仅需秒级时间），从数学上穷举排除单拍翻译逻辑失真！
   - **第二道防线（零 `sorry` 红线、非空真见证与分层引理生成）**：
     - **严禁静默输出 `by sorry`**（彻底杜绝 `Sparkle` 断言宏假阳性隐患）：凡 `v05_decide` 能当场闭合的健康度定理（如复位消 X、单拍组合锥引理、无异常 `$stop`）直接生成完整证明；需人工/智能体补充归纳不变式的高阶定理（成对包含 **Safety + Bounded Progress**）独立输出至待证规格模板，并**强制配对生成 `non_vacuous_witness`（`∃ inp, TopPre inp`）与黑箱契约 `realizable` 见证目标**，杜绝前提矛盾导致的空真伪证明；
     - 遇到 $\ge 12$ 位乘法器/MAC 等纯 SAT 易超时的宽算术子结构时，自动发射基于 `Verilog05.Algebra` 的 `C3` 二值 `BitVec` 代数退化切点引理（而非盲目全模块位爆破）。
   - **第三道防线（全自动 `TrustAudit` 公理闭包与 `lean4checker` 内核重放签核）**：
     - 每次构建末尾自动运行 `verify/trust_audit.py`，通过 `Lean.collectAxioms` 审计全部定理的信任等级（严格限制在 `C3` 纯内核或 `C2` `bv_decide`），扫描源码拦截任何 `sorry`、自定义命题 `axiom`、`@[implemented_by]`/`@[extern]` 与 `debug.skipKernelTC`，执行 `lean4checker` 内核重放，并自动生成 **5 行 `Lean Proof Trust Statement` 流片签核报告**。

5. **为什么采用“主硬件 + 独立伴随 Debug 文件”与“统一回归 `Verilog05` 的黑箱承接”，而不提前硬编码 SRAM/PLL 死模板？**
   - **主硬件与非可综合伴随文件解耦**：当模块含有宏控调试/断言代码时，既允许前端按宏开关裁剪只发射纯硬件 `<Mod>.lean`（仅 `import Verilog05.Prelude`），也允许连同控制条件将 `$display`/`$stop` 忠实输出至独立伴随文件 `<Mod>Debug.lean`（`import Verilog05.NonSynth`，通过 `DebugSidecar` + `attachDebug` 按需挂载），彻底避免非可综合代码干扰核心 RTL 模型。
   - **黑箱 IP 不绑死硬核模板**：不同工艺厂（TSMC/SMIC 等）的硬核端口与协议各异；`tranx` 只需识别哪些模块是 IP——若有 `sim_version`（`.v`），直接调用已就绪的 `SysTasks + NonSynth` 翻译其行为模型；若为纯无源码黑箱，仅发射遵循 `Verilog05` 端口类型的 `blackBoxStubModule` + `BlackBoxSpec`（含 `realizable` 非空真见证槽位）骨架，交由 LLM 或验证人员按手册填入行为或约束。

---

## 三、 `./tranx/` 目录结构规划与分阶段实施路线图

### 3.1 拟建目录结构（每个子目录在创建时均同步配备 `AGENTS.md`）

```text
tranx/
├── AGENTS.md                   # 翻译器总导航入口（已就绪）
├── plans.md                    # 本调研与多模式架构实施计划（已就绪）
├── cli.py                      # 命令行入口（支持 `--mode {strict-rtl,rtl-debug,sim-behavioral,blackbox-ip}`、
│                               #   `--blackbox <mod>`、`--init-semantics {asic-x,sim-initial}`、`--strip-nba-unit-delay`、`--cosim`）
├── frontend/                   # [Stage 1 & 2A] slang / pyslang 前端接入、宏预处理与四模式语法分级
│   ├── AGENTS.md
│   ├── slang_bridge.py         # 调用 pyslang 编译全工程（含 `translate_off` 开关控制）、绑定 parameter、保留源行号与注释
│   └── mode_classifier.py      # 四模式语法分级路由器（识别 Pure-RTL / Debug-Assert / Sim-Behavioral / BlackBox-IP 并按策略放行或拦截）
├── ir/                         # [Stage 2B & 3] 保结构四态中间表示、SSA 转换遍与仿真/调试/黑箱专用降级遍
│   ├── AGENTS.md
│   ├── hir.py                  # V2L-HIR 数据结构（显式携带精确位宽 width、符号 signedness 与语句语义层级标签）
│   ├── sir.py                  # V2L-SIR 纯函数化模块/状态转移 IR（支持主功能输出、Debug 侧通道、Probes 探针束与 BlackBox 契约槽位）
│   ├── type_lowering.py        # 严格实现 IEEE 1364 上下文位宽拉伸（如 add3Ctx、divCtx/remCtx、移位扩展、有符号动态切片）
│   ├── comb_topo.py            # 组合逻辑依赖图构建、Tarjan SCC 真假组合环检测与拓扑排序
│   ├── proc_ssa.py             # always @* / always @(posedge clk) 阻塞/非阻塞赋值 SSA 化、Latch 检测与局部切片更新归约
│   ├── sim_debug_lowering.py   # `$display/$time` 日志流提取、`$stop/$finish` 安全断言升格、`#delay`/`specify` 消解、
│   │                           #   `initial`+`$readmemh` 加载、多拍 `@/wait/repeat/task` 状态机/Tick 降级及 `force/release` 钩子
│   └── blackbox_lowering.py    # 空壳/加密/`--blackbox` 模块识别、`BlackBoxContract` 模板匹配（SRAM/FIFO/PLL/CDC/Pad）与行为级 IP 降级抽象
├── codegen/                    # [Stage 4A & 4B] 高可读 Lean 4 (`Verilog05`) 代码、黑箱契约与零 `sorry` 验证骨架生成器
│   ├── AGENTS.md
│   ├── lean_emitter.py         # 生成自顶向下 `Module InPorts OutPorts`（及可选 `VModule`）、`DebugTrace`/`SimDriver` 与双语对照注释
│   ├── contract_emitter.py     # 生成黑箱 IP `BlackBoxContract`（含 `realizable` 可实现性见证槽位）、标准硬核模板绑定及全称量化组合封装
│   └── proof_scaffold.py       # 严守零 `sorry` 红线：生成复位消 X、`$stop` 安全定理、`non_vacuous_witness` 非空真见证、宽算术代数切点与 Safety+Progress 骨架
├── verify/                     # 自动化翻译核验、LRAT 证书桥接与 `TrustAudit` 流片签核引擎
│   ├── AGENTS.md
│   ├── cosim_runner.py         # 自动生成 `.v` testbench 与 `.lean` `#guard` 校验文件，驱动 `iverilog` 四态波形与调试日志互锁核验
│   ├── lrat_cec_bridge.py      # 二值单拍 Miter 等价性证书桥接（调用 Yosys/ABC/CaDiCaL 导出 LRAT 证书并在 Lean 内穷举校验 `/T → /A` 等价性）
│   └── trust_audit.py          # 全定理 `collectAxioms` 闭包分级（`C0–C3`）、`skipKernelTC`/`sorry` 源码扫描、`lean4checker` 重放与 5 行签核卡生成
└── tests/                      # 单元测试与四模式端到端回归测试套件（pytest）
    └── AGENTS.md
```

---

### 3.2 与全局底座扩展计划（`../plans.md` Phase 7–11）的协同映射关系

| 全局底座层级（[`../plans.md`](../plans.md)） | Lean 4 底座目标模块 | 对应 `tranx` 编译器阶段 | 协同衔接状态 |
| :--- | :--- | :---: | :--- |
| **1) 核心可综合硬件层（已完成）** | `basic/Verilog05/Prelude.lean`（五层核心 + `Syntax` + `Tactic`） | **Phase T0 – T3** | 目标 API 已冻结并经 `ModuleCases`（11 例）与 `SyntaxTests`（6 例）实证，可直接对接自动编译。 |
| **2) 系统调用层（已完成）** | `basic/Verilog05/SysTasks.lean`（`SysTrace`、`stopFlag`、`$readmemh/b` 等） | **Phase T4 – T5** | 已落盘冻结并经 `NonSynthCases` 实测与 `iverilog` 逐字对齐。 |
| **3) 不可综合语法与伴随/黑箱层（已完成）** | `basic/Verilog05/NonSynth.lean`（`InitMode`、`runClosedLoopTB`、`withForce`、`DebugSidecar`、`BlackBoxSpec`） | **Phase T4 – T6** | 已落盘冻结；无源码黑箱统一发射 `blackBoxStubModule` + `BlackBoxSpec` 骨架（不预置死板 SRAM 模板）。 |
| **4) 非可综合与黑箱语法测例（已完成）** | `cases/syntax_tests/`（`ns01..ns03`，并入 Lake 目标 `SyntaxTests`） | **Phase T4 – T7 验收基准** | 已完成 `NS01`（伴随 Debug 分离）、`NS02`（仿真版/纯黑箱 IP）、`NS03`（闭环反应式 TB）端到端核验。 |

---

### 3.3 八阶段递进实施路线图与验收里程碑（Phase T0 – Phase T7）

| 阶段 | 阶段名称 | 核心交付内容 | 里程碑硬性验收标准 |
| :---: | :--- | :--- | :--- |
| **Phase T0** | **前端基础设施与四模式语法分级器** | 在 `pptv2l` Conda 环境中集成锁定 `pyslang`；实现 `frontend/slang_bridge.py` 与 `mode_classifier.py`，能够解析任意含综合/调试/仿真/黑箱构造的 `.v` 工程，输出带精确 IEEE 位宽/符号属性、源码行号与四级模式分类报告的 HIR 快照。 | 对 `MinimalCases`（6 例）、`cases/real/rtl/*.v`（10 例）与 `SyntaxTests`（`st01..st06` + `ns01..ns03`）全部模块零报错完成 Elaboration；对含 `#delay`/`$display`/`initial`/空壳黑箱的测试样本能按 4 种 `--mode` 精准分流或报行号诊断。 |
| **Phase T1** | **表达式与纯组合模块自动翻译** | 完成 `ir/hir.py`、`ir/type_lowering.py`（覆盖上下文除法/取模、有符号负数动态切片与大小端偏移选择）、`ir/comb_topo.py`、`always @*` 的 SSA + `MuxMergeable` 规约及 `codegen/lean_emitter.py` 组合部分。 | 全自动翻译 `min_comb_alu.v`、`min_comb_loop_gen.v`、`priority_encoder.v` 及极端表达式压力测例 `st01`–`st03`，生成自顶向下 `Module` 代码一次通过 `lake build` 并与 `iverilog` 100% 匹配。 |
| **Phase T2** | **同步/异步复位时序模块与存储器自动翻译** | 实现 `ir/proc_ssa.py` 对 `always @(posedge/negedge clk ...)` 的进程规约：精确处理阻塞临时变量与非阻塞旧态读取、后写覆盖、局部动态切片更新（`updateHiLo`/`updateBit`/`updatePlusSlice`）、`HasInitX` 四态初态及 `RegMem`（含负数有符号地址越界保护）。 | 全自动翻译全部单模块黄金时序测例（`sync_reset`、`serv_*`、`axis_*`、`uart_*`）及压力测例 `st04`–`st05`，全部生成标准 `Module` 代码并一次通过 `lake build`！ |
| **Phase T3** | **多模块层次化例化、工程级预处理与白盒探针** | 支持多文件工程（`-I`、`-D`、`` `include ``）、跨模块实例树拓扑翻译、参数特化去重、`Module.instantiate` + `portWire` 端口隐式转换、`MooreModule` 假性组合环解耦，以及跨层次只读白盒探针 `ProbedModule` 导出。 | 全自动翻译 `min_hier_mac.v`、`UartLoopback`（`uart_tx + uart_rx`）、`st06_hier_tri_and_port_adapt.v` 及含跨子模块内部寄存器探针的顶层子系统。 |
| **Phase T4** | **调试代码与内嵌断言自动提取（`rtl-debug` 模式）** | 对接 `Verilog05.Debug`：在 `sim_debug_lowering.py` 中实现 `$display/$write/$strobe/$time` 向纯函数 `DebugTrace` 的转换，`translate_off` / `` `ifdef SIM `` 调试块条件保留，`$dumpvars` 波形表绑定，以及 **`$stop` / 错误分支向虚拟安全信号与形式化安全定理的自动升格**；支持 `--strip-nba-unit-delay` 与 `specify` 功能剥离。 | 对 `cases/non_synth_and_ip/dbg_*.v` 全自动生成带 `DebugTrace` 的 Lean 模型与 `no_stop` 安全定理脚手架：`#eval` 打印日志与 `iverilog` 一致，且 `v05_decide` / 归纳证明顺利证出无异常中止（植入 Bug 时能自动给出反例轨迹）。 |
| **Phase T5** | **不可综合仿真与 Testbench 自动降级（`sim-behavioral` 模式）** | 对接 `Verilog05.Sim`：实现 `--init-semantics={asic-x,sim-initial}` 初态切换与 `$readmemh/$readmemb` 数据加载；将含 `@(posedge clk)`、`wait`、`repeat`/`while`、行为 `task` 的多拍过程激励编译为周期状态机（Cycle-FSM），对多延时 `#N` 异步激励支持 `TickSignal` 微拍降级，并支持 `force`/`release` 故障注入钩子。 | 全自动将 `cases/non_synth_and_ip/sim_*.v`（含 `$readmemh` 存储镜像及完整自检 Verilog Testbench）与被测 DUT 一并翻译至 Lean 4，无需外部仿真器即可在 `lake build` 中闭环跑通全套仿真激励！ |
| **Phase T6** | **黑箱 IP 双轨建模与组合契约生成（`blackbox-ip` 模式）** | 对接 `Verilog05.BlackBox`：实现 `blackbox_lowering.py` 与 `contract_emitter.py`——对无源码/空壳/`--blackbox` 模块自动生成 `BlackBoxContract` 契约桩（支持一键绑定 SRAM/FIFO/PLL/CDC/Pad 标准模板）、`'bx` 仿真回退与全称量化 `assumeEnv/guaranteeIP` 组合证明骨架；对仅提供行为级仿真 `.v` 的第三方 IP 自动生成降级 `SimModule` + 契约符合性互锁校验脚本。 | 在 `bb_stub_*.v`（无源码硬核）与 `bb_sim_*.v`（Foundry 风格行为级仿真 SRAM/接口 IP）上实现全自动翻译与组合证明骨架生成，完整跑通“调用方协议检查 + 全称量化黑箱健全证明 + 仿真模型契约核验”闭环！ |
| **Phase T7** | **全栈差分/LRAT 证书门禁、`TrustAudit` 签核与 `.sv` + SVA 演进** | 完成 `cosim_runner.py` + `lrat_cec_bridge.py`（二值单拍 LRAT 等价证书核验）+ `trust_audit.py`（`C0/C1` 零容忍、`lean4checker` 重放与 5 行 `Trust Statement` 自动签发）；依托 `slang` 扩展 `namespace SV17` 与 SVA `assert/assume property` 对接。 | **流片级发布门禁**：全套测例实现 **100% 零 `sorry`/`C2–C3` 认证 → `lean4checker` 重放全绿 → `iverilog` 差分 + LRAT 单拍等价证书双通过 → 非空真见证齐全**，支撑工业级含黑箱宏与断言的 `.v`/`.sv` 芯片签核。 |
