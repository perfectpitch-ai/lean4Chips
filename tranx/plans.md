# `tranx/plans.md` — PPTV2L 翻译器本体深度调研与架构实施计划

> **定位与目标**：在 `Verilog05` Lean 4 四态语义底座（[`../basic/Verilog05/`](../basic/Verilog05/)）与 10 个开源黄金测例手工基准（[`../cases/lean_ref/GoldenCases/`](../cases/lean_ref/GoldenCases/)）已全部落盘并通过形式化证明与 `iverilog` 联合仿真核验的基础上，制定**自动化翻译器本体（`tranx`）**的技术路线、选型依据与分阶段实施计划。
>
> **终极愿景锚点**：面向**可流片芯片级 RTL（同时覆盖 `.v` Verilog-2005 与未来的 `.sv` SystemVerilog）**，做到**语义零失真（四态精确）、译后代码工整可读、自动差分校验闭环、且直接对接 `v05_decide` 与归纳证明自动化**。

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
  原始 RTL 工程 (.v / 未来 .sv, 含 `include / `define / parameter / generate)
        │
        ▼  [Stage 1: 标准前端解析与 Elaboration — 基于 slang / pyslang]
  Elaborated Typed AST (已完成宏展开、精确 IEEE 上下文位宽/符号标注、实例参数绑定、源位置映射)
        │
        ▼  [Stage 2: 高阶保结构四态 IR 提取 — V2L-HIR (High-Level Structured RTL IR)]
  保留模块端口/wire/reg 原名、原始表达式层级、if/case/casez、有界 for 与可保留的 generate 结构；
  同时执行可综合 RTL 静态门禁检查（无不可综合延时控制、无意外锁存器告警、无真组合环）
        │
        ▼  [Stage 3: 纯函数化 SSA 规约与拓扑排序 — V2L-SIR (Structured Functional IR)]
  • 连续赋值与组合块 (`assign` + `always @*`) 按依赖图拓扑排序；
  • 块内阻塞赋值 `=` 转为保名 SSA `let` 链与 `vif` / `vcase` / `vcasez` / `vfor`（多变量赋值自动打包为 `MuxMergeable` 元组/结构体）；
  • 时序块 (`always @(posedge clk ...)`) 聚合为原子状态更新函数（严格保证 `<=` 读取当拍旧状态 `s.reg`，局部切片更新转为 `updateHiLo`/`updateBit`/`updatePlusSlice`）；
  • 层次化子模块调用绑定 `portConn`（若有 Moore 输出反馈则自动识别拆分为 `MooreModule`）。
        │
        ├──────────────────────────────────────────────────────────┐
        ▼  [Stage 4A: 高可读 Lean 4 代码生成器]                    ▼  [Stage 4B: 验证骨架与差分仿真生成器]
  `<Module>.lean`                                            `<Module>Proof.lean` + `<Module>CoSim.lean`
  • `import Verilog05.Prelude` + `open Verilog05`            • 自动生成与 `iverilog` 逐拍互锁的 `#guard`/`decide` 差分校验；
  • 保留原名的 `Inputs`/`State`/`Outputs` 与 `VModule`       • 自动生成四层验证骨架（二值保持性/复位安全性/组合锥引理/
  • 使用 `?ᵥ`、`⟦hi : lo⟧`、`⟦base +: w⟧`、`==ᵥ` 等高可读记号   `VModule.invariant` 归纳模板），内置 `v05_decide` 一键驱动！
  • 自动附带原 Verilog 关键语句行号与源码对照注释
```

### 为什么这样设计？（四大核心决策依据）

1. **为什么用 `slang` / `pyslang` 做前端，而不是自己手写 Verilog Parser 或用 Yosys？**
   - **避免重造轮子与长尾语法泥潭**：Verilog-2005 与 SystemVerilog 的预处理器、两遍式上下文位宽/符号传染（IEEE 1364 Sec 5.4/5.5）和 `generate` 作用域规则极其繁琐。`slang` 已经以工业级质量 100% 实现了这些规范（被 LLVM CIRCT 官方采用），并可通过 `pyslang` 在我们现有的 `miniconda3/envs/pptv2l` Python 3.10 环境中直接以库方式调用（亦可编译原生 `slang --ast-json` CLI）。
   - **天然打通 `.v → .sv` 演进路线**：`slang` 同时原生支持 IEEE 1364-2005（`.v`）和 IEEE 1800-2017/2023（`.sv`，包括 `logic`、`always_comb`、`always_ff`、`typedef enum`、`struct packed`、`interface`），未来升级支持 `.sv` 时**无需更换前端**！
   - **完美保留人类可读性**：不同于 Yosys 会把代码打碎成匿名门级网表，`slang` 的 Elaborated AST 完整保留了每一个源码级 `if/else`、`case`、`for`、具名 `wire`、参数表达式与原始行列号，使我们生成出的 Lean 4 代码能像 `GoldenCases/*.lean` 一样与原 `.v` 逐行工整对照。

2. **为什么翻译器主体用 Python（`pptv2l` 环境）编排，而把语义核与证明策略留在 Lean 4（`Verilog05`）？**
   - 前端 AST 遍历、依赖图拓扑排序（Tarjan SCC 组合环检测）、SSA 变量版本化、源码注释对齐排版以及调用 `iverilog` / `vvp` 生成差分测试向量，在 Python 3.10（配合 `pyslang`、`jinja2`/AST Pretty-Printer、`pytest`）中开发迭代效率极高、调试极其直观；
   - 而**形式化可信基（TCB）的最终裁判权**仍在 Lean 4 内核与我们已经过严格证明的 `Verilog05` 语义库手中：生成的每一份 `.lean` 文件都必须通过 `lake build` 类型检查、与 `iverilog` 的编译期 `#guard`/`decide` 逐拍比对，以及 `v05_decide` 内核证书校验！

3. **如何在自动化翻译中保留“近乎手写级”的 Lean 4 可读性？**
   - **绝不盲目内联具名 `wire`**：凡源码中显式声明的 `wire` / 局部信号，在拓扑排序后一律生成同名 `let <wire_name> : VVal ... := ...`，并附上 `-- 对照 [L42]: assign ...` 溯源注释；
   - **保留高阶运算与切片语法**：直接映射到 `Verilog05.Syntax` 的 `c ?ᵥ t : f`、`x⟦hi : lo⟧`、`x⟦k⟧`、`x⟦base +: w⟧`、`==ᵥ`、`&&ᵥ`、`repBit`、`VVal.splitHiLo`；
   - **结构化保留有界循环**：当过程块 `for` 循环边界为编译期常数且无跨迭代复杂提前跳出时，优先生成 `vfor count init fun (i : integer) acc => ...` 而非在文本层硬展开成几百行重复代码（把展开工作交给 Lean 的 `simp` / `v05_decide`！）；当用户开启 `--unroll-loops` 或 `generate` 分支改变状态结构体类型（如 `serv_bufreg` 的 `W=1` vs `W=4`）时，则由 Elaboration 精确特化展开。

4. **如何保证翻译器自身没有翻错？（双重健全性防线）**
   - **第一道防线（自动化差分联合仿真 Co-Simulation Gate）**：每次翻译模块 `M.v` 生成 `M.lean` 时，翻译器自动生成随机 + 边界（含复位、全 `0`、全 `1`、最高位翻转、上电 `'bx` 自清零）激励，一边喂给 `iverilog -g2005` 跑出黄金响应，一边写入 `M_CoSim.lean` 用 `#guard` 在 `lake build` 时强制逐拍核对。任何 1 比特或 1 拍的语义偏差都会在编译期立即拦截！
   - **第二道防线（四态 X-安全性与分层引理自动生成，吸收 `Rtl2lean` 与 `sparkle` 精华）**：自动为每个翻译出的模块生成基础健康度定理（例如“复位后所有受控输出进入确定二值态 `isTwoState = true`”——直接用 `v05_decide` 自动证出，若原 RTL 存在漏复位导致的流片 X 泄露隐患，证明器会立即给出反例赋值！），并按“组合辅助引理 → 单拍 `step`/`out` 规约引理 → `VModule.invariant` 归纳框架”输出分层证明脚手架。

---

## 三、 `./tranx/` 目录结构规划与分阶段实施路线图

### 3.1 拟建目录结构（每个子目录在创建时均同步配备 `AGENTS.md`）

```text
tranx/
├── AGENTS.md                 # 翻译器总导航入口（已就绪）
├── plans.md                  # 本调研与架构实施计划（已就绪）
├── cli.py                    # 命令行入口（如 `python -m tranx.cli input.v -o Out.lean --top mod --param W=4 --cosim`）
├── frontend/                 # [Stage 1] slang / pyslang 前端接入、宏预处理与 Elaborated AST 提取
│   ├── AGENTS.md
│   ├── slang_bridge.py       # 调用 pyslang 编译工程、绑定顶层 parameter 重载、收集源行号与注释
│   └── subset_checker.py     # 可综合 Verilog-2005 子集门禁检查（拒绝非可综合延时/事件控制，精准报行号）
├── ir/                       # [Stage 2 & 3] 保结构四态中间表示与纯函数化 SSA 转换遍
│   ├── AGENTS.md
│   ├── hir.py                # V2L-HIR 数据结构（显式携带每个节点的精确位宽 width 与符号 signedness）
│   ├── sir.py                # V2L-SIR 纯函数化状态转移 IR
│   ├── type_lowering.py      # 严格实现 IEEE 1364 上下文位宽拉伸（如 add3Ctx、移位左端扩展、参数乘法宽度）
│   ├── comb_topo.py          # 组合逻辑依赖图构建、Tarjan SCC 真假组合环检测与拓扑排序
│   └── proc_ssa.py           # always @* / always @(posedge clk) 阻塞/非阻塞赋值 SSA 化、Latch 检测与局部切片更新归约
├── codegen/                  # [Stage 4A] 高可读 Lean 4 (`Verilog05`) 代码生成器
│   ├── AGENTS.md
│   ├── lean_emitter.py       # 生成结构工整的 Inputs/State/Outputs、MuxMergeable 实例、VModule 与双语对照注释
│   └── proof_scaffold.py     # [Stage 4B] 自动生成二值保持性/复位消 X 定理与分层验证骨架（调用 v05_decide）
├── verify/                   # 自动化 `iverilog` ↔ Lean 4 差分仿真闭环引擎
│   ├── AGENTS.md
│   └── cosim_runner.py       # 自动生成 `.v` testbench 与 `.lean` `#guard` 校验文件，驱动 iverilog + lake build 互锁比对
└── tests/                    # 单元测试与端到端回归测试套件（pytest）
    └── AGENTS.md
```

---

### 3.2 六阶段递进实施路线图与验收里程碑

| 阶段 | 阶段名称 | 核心交付内容 | 里程碑硬性验收标准 |
| :---: | :--- | :--- | :--- |
| **Phase T0** | **前端基础设施就绪与 AST 探针** | 在 `pptv2l` Conda 环境中集成并锁定 `pyslang`（或编译本地 `slang` C++20 库）；实现 `frontend/slang_bridge.py` 与 `subset_checker.py`，能够解析任意 `.v` 文件并导出带精确 IEEE 位宽/符号属性与源码行号的 JSON/HIR 快照。 | 对 `cases/minimal/verilog/*.v`（5 例）与 `cases/verilog/*.v`（10 例）全部 15 个模块零报错完成 Elaboration，且自动提取的每个子表达式位宽/符号与 `.knowledge/verilog/02-types-bitwidth-and-signedness.md` 100% 一致。 |
| **Phase T1** | **表达式与纯组合模块自动翻译** | 完成 `ir/hir.py`、`ir/type_lowering.py`、`ir/comb_topo.py`、过程块 `always @*` 的 SSA + `MuxMergeable` 规约（含 `if/else`、`case`/`casez`、静态 `for` 循环、无意锁存器告警）及 `codegen/lean_emitter.py` 组合部分。 | 全自动翻译 `min_comb_alu.v`、`min_comb_loop_gen.v` 与 `priority_encoder.v`（不同 `WIDTH` 与 `LSB_HIGH_PRIORITY` 配置），生成的 `.lean` 文件一次通过 `lake build`、可读性对齐手工参考模型，且与 `iverilog` 随机/穷举激励 100% 匹配。 |
| **Phase T2** | **同步/异步复位时序模块与存储器自动翻译** | 实现 `ir/proc_ssa.py` 对 `always @(posedge/negedge clk [or posedge rst / negedge rst_n])` 的单/多进程聚合：精确区分阻塞赋值临时变量与非阻塞赋值旧态读取、同一寄存器多次 `<=` 后写覆盖与局部区间更新（`r[0] <= ...`、`r[i*W +: W] <= ...`）、声明期初值 vs `HasInitX` 全 `'bx` 初态、以及 `RegMem` 二维数组读写映射。 | 全自动翻译 `min_seq_counter.v`、`min_seq_async_acc.v` 及全部剩余单模块黄金测例（`sync_reset.v`、`serv_aligner.v`、`serv_alu.v`、`serv_bufreg.v`、`axis_frame_len.v`、`uart_tx.v`、`uart_rx.v`、`axis_crosspoint.v`、`serv_csr.v`），全部一次编译通过！ |
| **Phase T3** | **多模块层次化例化与工程级预处理支持** | 支持多文件工程（`-I` 包含目录、`-D` 宏定义、`` `include ``）、跨模块实例树自底向上拓扑翻译、实例参数 `#(.P(v))` 特化命名去重、端口 `portConn` 位宽/符号适配及 `MooreModule` 假性组合环自动解耦。 | 全自动翻译 `min_hier_mac.v` 以及由 `uart_tx.v + uart_rx.v` 或 `serv_alu.v + serv_bufreg.v + serv_csr.v + serv_aligner.v` 组成的顶层互连子系统。 |
| **Phase T4** | **自动化差分仿真（Co-Sim）与四层证明骨架生成** | 完成 `verify/cosim_runner.py`（一键执行 `.v → .lean → iverilog 激励采样 → Lean #guard 核验`）与 `codegen/proof_scaffold.py`（自动生成 X-check 复位消 X 定理、锥体分解辅助引理与 `VModule.invariant` 模板）。 | **V1 核心发布门禁**：在全部 5 个极简模块 + 10 个开源黄金模块上实现 **100% 无人干预全自动翻译 → 100% `lake build` 零警告通过 → 100% `iverilog` 1000+ 拍随机/边界差分测试零误差 → 100% 自动兼容现有功能规格定理证明**！ |
| **Phase T5** | **向 SystemVerilog（`.sv`）可综合流片子集平滑演进** | 依托 `slang` 已有的 IEEE 1800 前端能力，在 `basic/` 新增 `namespace SV17`（复用底层 `FourVec`/`VVal`/`VModule` 内核），在 `tranx` 中增量映射 `logic`、`always_comb`/`always_ff`、`unique/priority case`、`typedef enum`、`struct packed`、`package` 与 `interface/modport`。 | 支持现代主流工业级 RISC-V / AI 加速器可综合 `.sv` 模块的一键形式化建模与验证。 |
