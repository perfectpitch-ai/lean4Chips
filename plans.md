# PPTV2L 阶段研发工作计划（Verilog2Lean 语义底座、非可综合/黑箱 IP 扩展与翻译器路线图）

相关文档：项目总览与治理协议见 [`./AGENTS.md`](./AGENTS.md) | 领域规范与映射知识核见 [`./.knowledge/AGENTS.md`](./.knowledge/AGENTS.md) | 自动化翻译器架构计划见 [`./tranx/plans.md`](./tranx/plans.md)

> **当前工程进度总览**：
> - **第一阶段（Phase 0 – Phase 6：可综合 RTL 核心语义底座与黄金/极限语法测例实证）**：**已完成**（核心库落盘于 [`./basic/Verilog05/`](./basic/Verilog05/)，对照与形式化证明落盘于 [`./cases/`](./cases/)，全工程 `lake build` 零 `sorry` 通过并完成代码审查校订与远端入库）。
> - **第二阶段扩展底座与四文件并行验证工作流定型（Phase 7 – Phase 8）**：**已完成**（系统调用与不可综合扩展底座落盘于 [`./basic/Verilog05/SysTasks.lean`](./basic/Verilog05/SysTasks.lean) 与 [`./basic/Verilog05/NonSynth.lean`](./basic/Verilog05/NonSynth.lean)；跨模块公共定理库落盘于 [`./theorems/`](./theorems/AGENTS.md)；全工程切换至 **`_Ports / _Rtl / _Spec / _Proof` 四文件并行解耦工作流**，旧版单文件测例 `.lean` 已清理，首发四文件样板 `MinVecMaxMerge` 在 [`./cases/minimal/`](./cases/minimal/AGENTS.md) 完成纯内核 `C3` 验证）。
> - **第三阶段（Phase 9 – Phase 11：自动化多模式翻译器 `tranx`、`C0–C3` 信任审计门禁与可复用通用硬件定理库渐进积累）**：**当前规划与待推进阶段**（见本文**第三部分**）。

---

## 一、初始工作计划草案的架构评估与关键修正

### 1.1 总体路线评估：战略方向非常正确
原草案提出的**“先自底向上在 Lean 4 中打磨‘数据类型 → 信号类型 → 组合/时序逻辑 → 层次模块 → 参数与语法扩展’语义底座（1–5 步），再用独立黄金 Verilog 用例（0 步）经由 LLM + 人工核验跑通底座（6 步），最后再开发自动化翻译器”**，是形式化验证工具工程中最稳健的路线。
- **核心优势**：如果在目标 Lean 4 语义底座（Target Semantic Library）尚未定型前就盲目编写自动编译器（Parser/Codegen），一旦在后续证明中发现底层信号表示难以表达反馈环或无法调用自动化证明 Tactic，整个翻译器后端都得推倒重写。先冻结并实证验证底座，能彻底消除这一最大返工风险。

### 1.2 四项核心技术评估与架构修正点

在保留原计划 `0 → 6` 自底向上脉络的前提下，针对草案中的具体技术构想（尤其是你专门提到的四态逐位构建与 `(data, cycle)` 信号二元组问题），做出如下关键技术修正：

#### 修正点 A（针对第 1 步）：四态（`0, 1, X, Z`）从 1-bit 到多 bit 的构建方式——必须采用“双平面 `BitVec` 编码”并严格区分 IEEE 1364 算术 `X` 传染规则
1. **语义陷阱修正**：在 `IEEE Std 1364-2005` 中，多比特加法 `a + b` **并不是**把四态 1-bit 全加器简单串联！标准规定：按位逻辑（`&`, `|`, `^`）逐位按四值真值表传播（例如 `1'b0 & 1'bx = 1'b0` 可吸收 `X`）；但**算术运算（`+`, `-`, `*`, `/`, `%`）只要任一操作数的任一 bit 为 `X` 或 `Z`，整个结果的所有位全部强制置为 `'bx`**！
2. **性能与可证明性修正**：若在 Lean 4 中用链表/数组 `Vector Logic4 w` 逐比特递归定义多比特运算，将丧失内核级 `Nat` 加速且无法对接 SAT 求解器 `bv_decide`。
   - **落地方案**：1-bit 层保留直观的归纳定义 `inductive Logic4 | b0 | b1 | x | z` 作为单比特规范基准；多比特向量 `LVec (w : Nat)` 底层采用**双平面原生 `BitVec w` 编码（Dual-Rail Encoding）**（用两个 `BitVec w` 位平面精确编码每一位的 `0/1/X/Z` 四种状态，并证明其与 `Fin w → Logic4` 同构）。这样所有多比特四态逻辑与算术运算底层全部化归为原生 `BitVec w` 位运算，`bv_decide` 可以直接对含 `X/Z` 的电路做全自动 SAT 证明，同时在无 `X/Z` 时零损耗退化为标准二值 `BitVec w`。
3. **补齐位宽扩展与符号属性**：Verilog 的 `c = a + b` 强依赖上下文位宽拉伸与有符号（`signed`）/无符号（`unsigned`）扩展（详见 [`.knowledge/verilog/02-types-bitwidth-and-signedness.md`](./.knowledge/verilog/02-types-bitwidth-and-signedness.md)），第 1 步必须同步纳入 `zeroExtend`、`signExtend`、拼接与切片原语。

#### 修正点 B（针对第 2、3 步）：信号类型 `(data, cycle)` 二元组行不行？—— 需从“积类型 `(Data, Cycle)`”翻转为“函数流类型 `Cycle → Data`”并配齐因果反馈算子
1. **直接回答：单纯的二元组 `(data, cycle)`（即积类型 `Data × Nat`）作为信号类型是行不通的。**
   - **原因 1**：`(d, t)` 只能代表**单一时刻 `t` 的一次孤立采样快照**，无法代表一根贯穿整个运行周期的硬件导线；当不同延迟路径的信号在组合逻辑汇聚（例如 `(d1, t)` 与反馈回来的 `(d2, t+1)` 相加）时，二元组丢失了信号在同一时刻对齐求值所需的轨迹信息。
   - **原因 2**：真实时序电路存在大量自反馈环（如计数器 `cnt <= cnt + 1` 或带使能保持 `if (en) q <= d`），单点二元组无法表达跨周期自引用不动点。
2. **精确落地方案：将二元组翻转为离散时间流函数 `Signal α := Nat → α`（即 `Cycle → Data`）**：
   - 它同样完美封装了【数据 `α`】与【时序周期 `t : Nat`】两维信息（`sig t` 即导线 `sig` 在第 `t` 个时钟周期上的数据值），并且让你在第 3 步设想的物理直觉得到最严格的数学兑现：
     - **组合逻辑（不改周期）**：按周期逐点映射（Pointwise Lifting），如 `Signal.add a b := fun t => a t + b t`（第 `t` 拍输出仅依赖第 `t` 拍输入）；
     - **时序逻辑（改变周期 `+1`）**：寄存器原语 `Signal.dff init d` 满足第 `0` 拍输出初态 `init`（未复位寄存器初态即为全 `'bx` 或任意符号初值），第 `t + 1` 拍输出 `d t`！
   - **解决 Lean 4 停机检查的关键拼图（因果反馈组合子 `Signal.loop` / 状态机内核）**：在 Lean 4 中不能直接写无保护的循环定义 `def cnt := dff init (cnt + 1)`（内核停机检查会拒绝）。第 3 步底座必须提供一个基于 `Nat` 原始递归的**因果状态反馈算子** `Signal.loop (init : S) (stepComb : S → I → S × O) : Signal I → Signal O`。它对内以确定性单步状态转移保证 100% 停机与 `bv_decide` 单步归纳友好，对外依然呈现为纯净的 `Signal I → Signal O` 信号映射函数！

#### 修正点 C（针对第 4 步）：模块嵌套时的“假性模块级组合环”解耦
- 当模块 A 与模块 B 互相连接（A 的输出接 B 的输入，B 的输出又接回 A 的输入），只要其中至少一侧是**纯寄存器直接驱动输出（Moore 输出）**，在物理硬件上就完全合法且无组合环。
- 若把模块仅封装为不可拆解的黑盒函数 `Signal In → Signal Out`，互连两个模块时在 Lean 4 中会产生函数级循环调用死锁。因此第 4 步的 `Module` 结构应采用**“显式状态转移描述子 `Circuit I S O` + 自动投射为信号映射函数 `toSignalFn : Signal I → Signal O`”**的双层结构：子模块嵌套就是父模块 `State` 聚合子模块 `State`（`S_parent = S_local × S_sub1 × S_sub2`），从根源上消除模块互连死锁。

#### 修正点 D（针对第 5、6 步）：区分“前端预处理展开”与“Lean 底座表达”，并在第 6 步增加“可证明性门禁”
1. **第 5 步边界厘清**：
   - `` `include ``、`` `define `` / `` `ifdef `` 属于**纯词法/文本级预处理**，不应在 Lean 4 语义底座中构造运行时对应物，而应制定《前端预处理与 Elaboration 消解规范》（规定翻译前统一做宏展开与文件包含内联）。
   - 模块 `parameter` / `$clog2` 与 `for` 循环 / `generate for` 则分为两类：既要在 Lean 4 底座中提供依赖位宽参数 `(W : Nat)` 与有界迭代组合子（`Fin.foldl` / `Vector`），也要明确何时在 Elaboration 期静态展开。
2. **第 6 步验收门禁补强**：除了人工核验代码可运行（编译通过 + `#eval` 仿真波形与 Verilog 仿真器一致）外，**必须增加“形式化定理可证性”实测**——为每个示例在底座上实际证出 1–2 条核心性质定理。只有“好写证明、Tactic 推得动”的底座，才真正具备支撑流片级形式化验证的价值。

---

## 二、第一阶段执行计划与完成归档：可综合 RTL 核心底座（Phase 0 – Phase 6，已完成）

> **目录治理提醒**：以下各阶段每新建一个工作目录（如 `./cases/`、`./cases/verilog/`、`./basic/` 等），执行任务的智能体必须按 [`./AGENTS.md`](./AGENTS.md) 规范同步建立该目录的 `AGENTS.md` 并更新上级索引。
>
> **落盘状态说明**：Phase 0 – Phase 6 已全部按期交付并超额扩展（实际落盘命名空间为 `Verilog05`，包含双平面四态向量 `LogicVec`/`VVal`、原名信号流 `wire`/`uwire`/`tri`/`reg`、顶层信号束模块 `Module` 与显式状态机 `VModule`/`MooreModule`、`v05_decide` 一键自动证明策略，以及 `MinimalCases`、`GoldenCases`、`ModuleCases` 和 6 组极端语法压力测试 `SyntaxTests`）。保留以下条目作为第一阶段基线记录。

### Phase 0：黄金基准用例库建设与 Lean 底座工程初始化
- **目标**：精选 6–8 个（每个 50–200 行左右）、已验证、单文件自包含即可综合的 Verilog-2005 模块，按梯度覆盖后续 1–5 步的全部特性，并初始化 Lean 4 Lake 工程骨架以便后续每步即时编译验证。
- **建议目录与内容**：
  - `./cases/verilog/`（存放 `.v` 源码及对应的简短自然语言功能规约/预期验证性质说明）：
    1. **纯组合运算类**（如多模式算术逻辑单元 ALU，覆盖四态位逻辑、有符号/无符号加减比较、拼接切片、`case`/`if-else`）；
    2. **基础同步时序类**（如带异步/同步复位、使能、加载的饱和计数器或移位寄存器）；
    3. **控制状态机类**（如经典 FSM 控制器或 Round-Robin 仲裁器，覆盖 `always @(*)` + `always @(posedge clk)` 双进程写法）；
    4. **片上存储结构类**（如单文件同步 FIFO，覆盖二维寄存器数组、读写指针回绕与空满标志）；
    5. **模块层次嵌套类**（单文件内包含顶层模块与 1–2 个子模块例化，既满足“单文件无外部文件依赖即可综合”，又靶向测试 Phase 4 的模块嵌套与端口位宽对齐）；
    6. **参数化与循环/宏语法类**（覆盖 `parameter`/`localparam`、`$clog2`、`for` 循环、`generate` 与局部 `` `define `` 宏，靶向测试 Phase 5）。
  - 初始化底座 Lake 工程（锁定 `lean-toolchain` 稳定版），确保每次提交均可执行 `lake build`。
- **交付验收标准**：所有 `.v` 用例无外部跨文件依赖、符合 `IEEE 1364-2005` 可综合规范，且覆盖上述六类语法特征。

---

### Phase 1：基础数据类型与多比特运算基座（Data Layer）
- **目标**：在 Lean 4 中完成从 1-bit 四态逻辑值到任意位宽向量及 Verilog-2005 标准运算符的精确定义与基础代数引理。
- **核心任务**：
  1. **1-bit 四态值 `Logic4`**：定义 `0, 1, X, Z` 归纳类型，严格按 `IEEE 1364-2005` 真值表实现单比特与、或、非、异或、同或及三态/条件合并语义。
  2. **多比特四态向量 `LVec (w : Nat)`**：采用双平面原生 `BitVec w` 编码实现固定位宽四态向量，建立与 `Fin w → Logic4` 的一致性桥接，并提供二值无 `X/Z` 判定谓词 `isTwoState` 及向纯 `BitVec w` 的无损投射。
  3. **Verilog-2005 全套基础运算原语**：
     - 位宽变换与结构操作：`zeroExtend`、`signExtend`、高位截断 `truncate`、拼接 `concat`、重复 `replicate`、静态/动态位切片（`+:` / `-:`）与局部位覆写 `bitUpdate`；
     - 按位、归约与移位运算：逻辑移位（`<<`, `>>`）与算术右移（`>>>`），严格区分有符号与无符号上下文；
     - 算术与比较运算：`+`, `-`, `*`, `/` (`udiv`/`sdiv`), `%` (`urem`/`srem`，注意遵循向零截断余数)、`==`, `!=`（遇见 `X/Z` 返回 `1'bx`）、`===`, `!==`（精确四态全等）、有符号/无符号大小比较，严格落实算术 `X/Z` 全向量传染与除零产生全 `'bx` 的规范语义。
- **交付验收标准**：`Data` 层通过 `lake build`；附带单元测试（`#eval` / `example`）覆盖有符号负数扩展、混合符号传染、算术 `X` 传染、除零产 `X` 等边界用例，且基础算子能被 `simp` / `bv_decide` 顺畅化简。

---

### Phase 2：离散时间信号流类型构建（Signal Layer）
- **目标**：在 `LVec w` 数据层之上引入离散时钟周期维度，构建兼具数据与时序语义的【信号类型】。
- **核心任务**：
  1. 定义离散时间同步信号类型 `Signal (α : Type) := Nat → α`（周期索引 `t : Nat` 对应第 `t` 个采样时钟周期），以及常用硬件线网别名 `Wire w := Signal (LVec w)`。
  2. 实现常量信号提升（`Signal.const`）、信号束打包/解包（同构转换 `Signal (A × B) ≃ Signal A × Signal B` 及针对命名端口 `structure` 的提升工具），使多端口并行信号与单复合信号可自由切换。
  3. 提供有限拍激励注入与波形采样辅助函数（`Signal.sample n sig : List α`），支持在 Lean 4 中直接打印前 `N` 个周期的直观硬件波形表。
- **交付验收标准**：能够在 `Signal` 层表达 `[7:0] a, b` 等多比特时变信号并输出多拍波形快照。

---

### Phase 3：组合逻辑与时序逻辑原语构建（Logic Layer）
- **目标**：实现“逻辑即信号到信号的映射（函数）——组合逻辑不改周期，时序逻辑推进周期”。
- **核心任务**：
  1. **组合逻辑算子库（零周期延迟，`t ↦ t`）**：
     - 将 Phase 1 的全部算术/位运算逐点提升（Pointwise Lift）到 `Signal` 层（支持如 `c = a + b` 的直接信号级运算）；
     - 提供多路选择器 `mux`（含条件为 `1'bx` 时按 IEEE 标准合并双分支相同位、不同位置 `X` 的精确语义）、优先级分支链（对应 `if-else` / `case` / `casez`）以及代表 `always @(*)` 顺序阻塞赋值规约结果的纯组合映射组合子。
  2. **时序逻辑原语库（跨周期推进，`t ↦ t + 1`）**：
     - 实现基础 D 触发器 `dff (init : α) (d : Signal α) : Signal α`（默认上电未复位初态为全 `'bx`）、带同步/异步复位及写使能的标准寄存器原语 `dffRstEn`，以及同步读写二维存储器阵列（Memory / RegFile）原语。
  3. **因果状态反馈组合子（`Signal.loop`）**：
     - 实现受控单拍延迟反馈不动点算子，使得含自反馈环的时序逻辑（如累加器、计数器、FSM 状态寄存器）无需绕过 Lean 终止性检查即可直接构造为良定义的 `Signal I → Signal O` 函数，同时提供将整条 `Signal` 上的全局时序性质（`∀ t, P (out t)`）化归为单步状态归纳证明的标准定理模板。
- **交付验收标准**：能在 `Logic` 层直接搭建纯组合算术通路和带反馈环的计数器/状态机，并通过 `#eval` 观察从第 0 拍 `'bx` 经复位清零再逐拍递增的正确时序行为。

---

### Phase 4：模块抽象与多层次嵌套组合（Module Layer）
- **目标**：将模块统一建模为可嵌套组合的“大逻辑映射”，支持真实 RTL 的层次化子模块例化（Instantiation）。
- **核心任务**：
  1. 定义标准硬件模块描述结构 `Circuit (I S O : Type)`（封装初态 `init : S` 与单拍组合/状态评估函数 `eval : S → I → S × O`，对纯组合模块特化为 `S = Unit`），并提供自动提升函数 `Circuit.runSignal : Circuit I S O → (Signal I → Signal O)`，对外保持“模块即 `Signal I → Signal O` 映射”的一致抽象。
  2. 实现模块级组合原语：串联、并联、层次化子模块状态聚合嵌套（父模块状态自动组合所有子模块实例状态）以及带跨模块 Moore 寄存器输出的互连反馈组合子（彻底避免假性模块级组合环死锁）。
  3. 实现 Verilog 模块端口连接适配器（Port Adapter）：严格按 `IEEE 1364-2005` 隐式连续赋值规则处理实参与形参位宽不一致时的符号/零扩展与截断。
- **交付验收标准**：使用底座成功构建至少一个两层及以上模块嵌套（含子模块互连）的复合电路模型，编译与多拍仿真全部通过。

---

### Phase 5：参数化、循环结构与预处理映射机制（Parameter, Loop & Preprocessing Layer）
- **目标**：补齐参数化 IP、循环结构与预处理指令到底座的规范化承载方案。
- **核心任务**：
  1. **Lean 4 底座原生参数化与循环组合子**：
     - 模块参数化：建立将 Verilog `parameter` / `localparam` / `$clog2` 映射为 Lean 4 函数类型/值参数（如 `(WIDTH : Nat)`、`Nat.clog2`）及位宽等式转换（`LVec.cast`）的标准范式；
     - 硬件循环结构：提供面向过程内静态有界 `for` 循环的状态折叠算子（`Fin.foldl` / `Nat.fold`）以及面向 `generate for` 规整阵列的子模块向量并联组合子（允许选择“保留参数化折叠结构”或“静态展开”两种模式）。
  2. **前端预处理与 Elaboration 边界规范文档化**：
     - 针对 `` `include ``、`` `define `` / `` `ifdef ``、异构 `generate if/case` 等纯文本/编译期消解语法，编写明确的《预处理与静态展开规程》（沉淀至 `.knowledge/mapping/`），规定此类语法在生成 Lean 4 代码前必须先完成预展开，不在 Lean 4 运行时底座中引入冗余语法外壳。
- **交付验收标准**：底座支持带 `parameter` 与 `$clog2` 位宽计算的通用参数化模块定义；预处理与静态展开规程文档齐全、边界无歧义。

---

### Phase 6：基于黄金用例的底座端到端打样与人工核验（Foundation Validation Gate）
- **目标**：以 Phase 0 准备的 `./cases/verilog/` 全部黄金示例为试金石，验证 Phase 1–5 构建的 `Verilog2Lean` 语义底座完整、坚实、可运行、**可证明**。
- **核心任务**：
  1. 由智能体（LLM）严格依据 Phase 1–5 的 Lean 4 底座库 API 与 `.knowledge/` 映射规范，将 `./cases/verilog/` 中的每个 `.v` 示例翻译为参考 Lean 4 文件（建议存放至 `./cases/lean_ref/`）。
  2. **执行三重闭环核验（联合人工审查）**：
     - **编译门禁（Compilation）**：所有参考 `.lean` 文件仅依赖 Phase 1–5 底座库即 `100%` 零错误、零 `sorry` 通过 `lake build`；
     - **仿真波形对齐门禁（Cycle-Accurate Equivalence）**：为每个用例构造多拍测试激励（涵盖复位前 `X` 态、复位释放、边界溢出与分支跳转），核验 Lean `#eval` 输出与标准 Verilog 仿真结果逐拍完全一致；
     - **形式化证明门禁（Proof Tractability）**：为每个参考用例在底座上实际编写并证出 1–2 条核心硬件性质定理（如复位确定性消除 `X` 态、状态机安全不变式、算术通路等价性），检验底座对 `bv_decide` / `grind` / `simp` 的实际友好度。
  3. 汇总人工核验中暴露的表达繁琐点或证明卡点，反向微调并**正式冻结 `Verilog2Lean` 底座 v1.0 接口**。
- **里程碑产出**：经人工签收确认的 `Verilog2Lean` Lean 4 核心底座库 + 成套 `Verilog <-> Lean 4` 黄金参考对照集（同时作为下一阶段自动化翻译器开发的回归测试基准集）。

---

## 三、第二阶段演进计划：调试代码、不可综合仿真语法、黑箱 IP 建模与多模式翻译器（Phase 7 – Phase 11）

真实可流片芯片级工程（SoC、处理器核、高速接口子系统）的源码树绝不可能只包含教科书式的纯可综合 RTL，而是不可避免地混杂着三类非可综合或半黑盒成分：
1. **内嵌调试与验证代码（Debug & Verification Code）**：由 `` `ifdef SIM `` / `` `ifndef SYNTHESIS `` 或 `// synopsys translate_off ... translate_on` 包裹的 `$display` 日志、`$time` 时间戳、`$stop` / `$finish` 致命错误拦截、`$dumpvars` 波形转储以及跨层次内部信号探针；
2. **不可综合仿真代码（Simulation & Testbench Code）**：RTL 触发器上附带的波形观察延时宏（如 ``q <= #`DLY d;``）、`initial` 块与 `$readmemh` / `$readmemb` 镜像加载、`specify ... endspecify` 时序检查块，以及 Testbench 中的时钟/复位发生器、`@(posedge clk)` / `#delay` / `wait` / `repeat` / `task` 多拍激励与 `force` / `release` 故障注入；
3. **黑箱 IP 模块（Black-Box IP Modules）**：芯片例化的 Foundry 存储器宏（SRAM / ROM / eFuse）、模拟与时钟硬核（PLL / SerDes PHY / DDR PHY / IO Pad）、标准单元原语（ICG 门控时钟、CDC 同步器）及第三方加密 IP——在工程交付中通常表现为**“仅提供不可综合的行为级仿真 `.v` 版本”**，甚至**“完全没有源码（仅有端口空壳 Stub 与数据手册）”**。

---

### 3.1 核心架构准则：硬件描绘与非可综合解耦的四层底座结构

结合芯片工程现实，整个 Lean 4 硬件语义底座按以下**正交四层文件结构**组织，确保可综合纯核零污染、非可综合部分独立成文件灵活调用，且黑箱 IP 统一回归 `Verilog05` 规范而无需提前硬编码特定 SRAM/PLL 死模板：

| 底座层级 | 对应 Lean 模块文件 | 状态 | 职责边界与调用约定 |
| :--- | :--- | :---: | :--- |
| **1) 核心可综合硬件层**<br>*(`数据 → 信号 → 逻辑 → 模块`)* | `Verilog05.Prelude`（聚合 `Basic` / `Signal` / `Logic` / `Module` / `ParamGen` / `Syntax` / `Tactic`） | **已完成** | 纯可综合硬件唯一默认入口，不含任何 `IO`、打印字符串或事件队列，保障综合等价与 `v05_decide` 高速求解。 |
| **2) 系统调用层**<br>*(System Tasks & Functions)* | [`./basic/Verilog05/SysTasks.lean`](./basic/Verilog05/SysTasks.lean) | **已完成** | 按需导入：提供四态 `%h`/`%b`/`%0d` 格式化、`$time`/`$stime`、纯函数事件流 `SysTrace`（`$display`/`$write`/`$strobe`/`$monitor`/`$stop`/`$finish` 渲染与 `stopFlag` 安全断言投射）、支持注释与 `@addr` 的 `$readmemh`/`$readmemb`、`$dumpfile`/`$dumpvars` 与 `$random`。 |
| **3) 其他不可综合语法层**<br>*(Non-Synthesizable Constructs)* | [`./basic/Verilog05/NonSynth.lean`](./basic/Verilog05/NonSynth.lean) | **已完成** | 按需导入：提供 `initial` 双初态开关（`asicX` vs `simInitial`）与分段激励、全因果结构递归记忆化的闭环反应式 Testbench 驱动器 `runClosedLoopTB`（支持多拍 `task`/`@(posedge clk)`/`wait`）、`#delay` 剥离与微拍时钟 `clockGen`/`always_tick_posedge`、`force`/`release`（`withForce`）及 `specifyBlock`。 |
| **4) 伴随分离与黑箱承接层**<br>*(Sidecar & Generic IP Stub)* | 集成于 [`./basic/Verilog05/NonSynth.lean`](./basic/Verilog05/NonSynth.lean) 第 5–6 节 | **已完成** | **伴随 Debug 分文件**：通过 `ProbedModule` + `DebugSidecar` + `attachDebug` 将模块内宏控调试代码剥离到独立伴随 `.lean` 文件按需开关；**黑箱 IP 统一承接**：不预写 SRAM 等具体硬核，有 `sim_version` 的 IP 经 1–3 层翻译为 Lean 模块，纯无源码黑箱由 `blackBoxStubModule` 生成 `'bx` 空壳并由 LLM/工程师填写带 `realizable` 见证的 `BlackBoxSpec`。 |

---

### 3.2 Phase 7 & Phase 8（已完成）：系统调用（`SysTasks`）、不可综合语法（`NonSynth`）与实证对拍（`NonSynthCases`）

- **已落盘交付成果**：
  1. **系统调用与不可综合语法底座**：[`./basic/Verilog05/SysTasks.lean`](./basic/Verilog05/SysTasks.lean) 与 [`./basic/Verilog05/NonSynth.lean`](./basic/Verilog05/NonSynth.lean) 全部零警告通过 `lake build`（技术细节沉淀于 [`.knowledge/framework/04-systasks-nonsynth-and-sidecars.md`](./.knowledge/framework/04-systasks-nonsynth-and-sidecars.md)）。
  2. **三组专项非可综合与黑箱 `.v ↔ .lean` 实证测例（并入 Lake 目标 `SyntaxTests`，目录 [`./cases/syntax_tests/`](./cases/syntax_tests/AGENTS.md) 下的 `ns01..ns03`）**：
     - **NS01（宏控 Debug 双文件分离与 `$stop` 安全定理）**：`Ns01FifoGuard.lean`（纯硬件主文件）+ `Ns01FifoGuardDebug.lean`（伴随 Debug 文件），控制台输出与 `iverilog -g2005 -DENABLE_DEBUG` 逐字符一致，并零 `sorry` 证出无限周期安全定理 `ns01_legal_protocol_never_stops` 与非空真见证 `ns01_legal_protocol_witness`；
     - **NS02（仅提供仿真版 `.v` 的第三方 LUT IP + 纯无源码黑箱 IP 组合验证）**：`Ns02SimOnlyLutIp.lean` 同时验证 `$readmemh`/`$readmemb`（含 `@04` 跳址未初始化 `'bx` 槽位与部分 `'bx` 字 `fx`）、`specify`、`InitMode` 切换，以及无源码纯黑箱 IP 在 `BlackBoxSpec` 下的全称量化组合定理 `parent_with_blackbox_twostate_sound`；
     - **NS03（完整闭环反应式 Testbench 与 `force`/`release` 故障注入）**：`Ns03TbForceAndTask.lean` 使用 `runClosedLoopTB` 闭环运行多拍行为级 `task send_req`、`wait(ack_done)`、`force`/`release` 故障注入、Postponed 区 `$strobe` 与 `$finish`，全部 `#guard` 与 `iverilog` 100% 吻合。

---

### 3.3 Phase 9：多模式自动化翻译器（`tranx`）工程实现与伴随/黑箱代码生成

在 `Prelude` + `SysTasks` + `NonSynth` 全栈底座与 [`./.knowledge/framework/06-four-stage-parallel-workflow.md`](./.knowledge/framework/06-four-stage-parallel-workflow.md) 四文件并行工作流定型的基础上，按 [`./tranx/plans.md`](./tranx/plans.md) 推进基于 `slang/pyslang` 的自动化翻译器：
0. **四件套标准发射流水线**：对每个输入模块 `<Mod>`，翻译器依次稳态输出：
   - `lean_ports/<Mod>_Ports.lean`：在 `namespace <Mod>` 下定义唯一 `Params`、`InputPorts`、`OutputPorts`；
   - `lean_rtl/<Mod>_Rtl.lean`：导入 `<Mod>_Ports`，生成纯硬件 `def rtl`（零规格、零定理）；
   - `lean_spec/<Mod>_Spec.lean`（Virtual Frame 初始模板）：导入 `<Mod>_Ports`，生成 `valid_params`、`assume_env`、`spec` 签名壳供 SPEC-LLM 对 RTL 盲写填空；
   - `lean_proof/<Mod>_Proof.lean`（稳态锁定考卷）：焊死 `env_realizable` 与 `satisfies_spec` 定理签名并在 `[PROOF_START .. PROOF_END]` 内先执行一轮默认 `v05_decide` 自动试探，未闭合的复杂模块再移交只读受限的 Prover-LLM 配合 [`./theorems/`](./theorems/AGENTS.md) 完成证明；
1. **宏控不可综合代码的灵活处理**：对简单模块内的宏控 Debug 代码，既支持由翻译器前端按宏定义裁剪只输出纯硬件 `<Mod>.lean`，也支持忠实保留控制条件并将不可综合系统调用单独发射为伴随文件 `<Mod>Debug.lean`；
2. **黑箱 IP 识别与双路径承接**：编译器自动识别工程中的 IP 模块——若有 `sim_version`（`.v`）则调用 `SysTasks + NonSynth` 翻译其行为模型；若为纯无源码空壳 IP 则生成符合 `Verilog05` 端口规范的 `blackBoxStubModule` + `BlackBoxSpec` 骨架文件供 LLM 或验证人员补全，严守生成代码零 `sorry` 红线；
3. **向 SystemVerilog（`.sv` + SVA）平滑演进**：依托 `slang` 原生 IEEE 1800 前端增量接入 `.sv` 可综合语法及并发断言。

---

### 3.4 Phase 10：证明信任分级审计（`TrustAudit`）与可复用通用硬件定理库积累（双论文融合体系）

融合两篇前沿硬件形式化论文的核心机制（详见知识核 [`.knowledge/framework/05-trust-profile-and-reusable-theorems.md`](./.knowledge/framework/05-trust-profile-and-reusable-theorems.md)）：
1. **信任边界分级与流片签核门禁（主“守”，吸收 Mahmud `arXiv:2612.19369`）**：
   - 采用 `Lean Proof Trust Profile (C0–C3 × M/T/A)` 审计全工程定理：坚持 `C3`（纯内核）与 `C2`（`bv_decide` LRAT 证书）白名单，通过 `collectAxioms` 闭包扫描、源码禁令扫描与 `lean4checker` 内核重放对 `C0/C1`（`sorry`、命题 `axiom`、`skipKernelTC`、未验证 `extern`）实施零容忍拦截；
   - 强制所有条件定理与黑箱契约配对非空真见证（Non-Vacuity / `realizable` Witness），并在单拍二值域引入可选的 `Yosys/ABC Miter → LRAT` 等价证书桥接以缩小前端 `/T` 信任边界。
2. **可复用通用硬件定理库与 `.knowledge/` 证明引导双库积累（主“攻”，吸收 `CircuitProver` `arXiv:2607.27259`）**：
   - **不急于盲目预造大而全的定理**，而是随真实芯片算术/控制模块验证任务渐进沉淀两层高复利资产：
     - *四态→二值桥接层*（框架侧）：在 `isTwoState` 无 X 前提下将 `VVal` 切片拼接与算术无损桥接至 `BitVec`/`Nat`；
     - *模块无关通用硬件定理库 + `.knowledge/` 证明引导条目*：将分块进位闭合（如 `block_sum_carry_closure`）、串并移位帧重组、环形 FIFO 指针守恒、Valid-Ready 握手反压等脱离具体模块名的纯 `C3` 定理与对应的 RTL 触发模式同步入库，使后续新模块验证只需证明局部单块/单拍语义即可一行复用全局结论。
