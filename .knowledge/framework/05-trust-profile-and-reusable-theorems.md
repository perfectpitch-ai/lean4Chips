# Lean 4 硬件证明信任分级框架与可复用硬件定理库指南

本文档整合两篇互补的前沿研究，确立 `PPTV2L` 的**证明可信度审计标准（主“守”）**与**跨模块可复用定理积累机制（主“攻”）**：
1. **信任边界与生态审计**：Yasir Mahmud, *"How Much Can You Trust a Lean 4 Hardware Proof? Trust Boundaries, Ecosystem Audit, and Certificate-Checking Costs"*, `arXiv:2612.19369` (https://arxiv.org/abs/2612.19369)
2. **可复用电路定理库与证明引导**：Ziyi Yang et al., *"CircuitProver: Agentic Lean 4 Theorem Proving with Reusable Circuit Proof Library for Hardware Verification"*, `arXiv:2607.27259` (https://arxiv.org/abs/2607.27259)

---

## 1. 证明信任分级体系（`Lean Proof Trust Profile: C0–C3 × M/T/A`）

### 1.1 二维评级定义
- **核验轴（`C0–C3`）**：
  - **`C3`（Kernel-only，最高级）**：仅由 Lean 内核及标准三公理（`propext`, `Classical.choice`, `Quot.sound`）检查；所有结构归纳、代数重写与 `rfl`/`decide` 定理均属此类。
  - **`C2`（Verified/Standard Native Execution）**：调用 `bv_decide`（即 `v05_decide` 的 SAT 分支，其位爆破器与 LRAT 证书检查器本身已在 Lean 内证明健全，额外信任编译器与运行时）或不含自定义覆写的 `native_decide`。
  - **`C1`（Native with Unverified Override，禁止）**：原生求值触及未证明等价性的 `@[implemented_by]` 或 `@[extern]` 函数。
  - **`C0`（Unchecked / Admitted，零容忍封杀）**：依赖 `sorry`、自定义命题公理（`axiom P : Prop`）或通过 `set_option debug.skipKernelTC true` 跳过内核检查。
- **硬件边界轴（`M / T / A`）**：
  - **`M`（Model）**：纯手写模型；
  - **`T`（Translated）**：经外部翻译器（`tranx`）连接 Verilog 源码；可通过 `iverilog` 四态联仿 `#guard` + 二值单拍 Miter 的 **LRAT 等价证书**双向加固；
  - **`A`（Artifact）**：定理直接陈述在电路交换文件字节流之上。

### 1.2 `PPTV2L` 强制信任卫生铁律
1. **禁用命题 `axiom` 表达黑箱 IP 或环境假设**：黑箱保证必须作为定理显式前提传入（`h_ip : spec.guaranteeIP inp (ipImpl inp) → ...`），绝不可写 `axiom sram_spec : ...`（否则定理降为 `C0` 且可能像生态事故案例那样推出 `False`）。
2. **强制配对非空真性见证（Non-Vacuity & Realizability Witness）**：
   - 每个 `BlackBoxSpec` 必须证明 `realizable : ∀ inp, assumeEnv inp → ∃ out, guaranteeIP inp out`；
   - 每个带环境前置约束 `EnvValid inp → Post` 的主定理，必须配套证出一条存在性见证 `∃ inp, EnvValid inp`（如 `Ns01FifoGuardDebug.lean` 中的 `ns01_legal_protocol_witness`），彻底杜绝前提自相矛盾导致的“假蕴含一切”伪证明。
3. **自动生成代码零 `sorry` 红线**：未闭合的高阶证明目标必须与已通过编译的证明模块物理隔离，严禁生成 `by sorry`。
4. **公理闭包 + 源码扫描 + `lean4checker` 重放三位一体审计**：因 `#print axioms` 无法检测 `debug.skipKernelTC`，流片签核门禁必须同时执行 `Lean.collectAxioms` 闭包分级、源码禁令扫描与 `lean4checker` 独立内核重放。

---

## 2. 可复用硬件定理库与证明引导双库架构（`CircuitProver` 路线）

### 2.1 为什么需要“通用硬件定理库”？（与 `v05_decide` 的黄金分工）
- **`v05_decide`（`C2` SAT 位爆破）的强项与边界**：极擅长固定位宽控制状态机、动态切片拼接与局部小位宽（4/8-bit）数据块的一键求解；但在**任意符号参数位宽（`∀ WIDTH`）**以及 **$\ge 12$ 位宽乘法器/除法器/大加法树**上，纯 SAT 求解器面临指数超时墙。
- **模块无关通用硬件定理（`C3` 纯内核证明）的降维打击**：将芯片中跨模块反复出现的数学与时序规律，抽离掉具体模块名、端口名和局部信号名，提炼为纯数学/序列闭合定理（例如分块进位加法闭合 `block_sum_carry_closure`、串并移位帧还原、环形 FIFO 指针守恒、Valid-Ready 反压不丢包定理）。验证新电路时，Agent 只需用 `v05_decide` 或短引理证出**单块/单拍局部条件**，即可一行调用库定理直接闭合全局任意位宽正确性！

### 2.2 在 `PPTV2L` 中的分层定位与双库协同形态
1. **三层知识沉淀结构（将在后续阶段按需渐进建设）**：
   - **底层（框架桥接层，`Verilog05` 侧）**：四态 `VVal` 在 `isTwoState` 无 X 条件下向原生 `BitVec` / `Nat`（如分块切片求和 `radixSum`、算术环运算）退化的桥接引理；
   - **中层（模块无关通用硬件定理库，独立 Lean 定理库如 `HwTheorems/`）**：按“数据通路算术（分块加/部分积乘/迭代除）”、“串并移位与帧协议”、“FIFO 与存储队列守恒”、“握手流水线与仲裁器活性”分类存放纯 `C3` 通用定理；
   - **上层（证明引导知识库，存放在本 `.knowledge/` 目录中）**：为每条通用定理配套记录**“RTL 结构触发特征（看到什么样的 Verilog 循环/状态机该联想到该定理）+ 调用挂接步骤 + 常见归约排障技巧”**，使智能体在验证新芯片模块时具备持续复利的证明积累能力。
