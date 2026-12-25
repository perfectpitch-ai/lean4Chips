# PPTV2L 终态全栈框架蓝图汇报（四层硬件/非可综合解耦底座 + 双库证明积累 + 信任分级签核）

> **文档定位**：本文件汇总当前已落盘的**四层正交 `Verilog05` 语义底座**（`1) 数据→信号→逻辑→模块` 纯核 + `2) 系统调用 SysTasks` + `3) 其他不可综合语法 NonSynth` + `4) 伴随分离与通用黑箱桩`），并展示融合 **`arXiv:2612.19369` 信任分级审计体系** 与 **`arXiv:2607.27259`（`CircuitProver`）可复用硬件定理双库体系** 后的终态全栈架构。

上级入口：[`./AGENTS.md`](./AGENTS.md) | 全局阶段规划：[`./plans.md`](./plans.md) | 翻译器实施计划：[`./tranx/plans.md`](./tranx/plans.md) | 已落盘底座：[`./basic/Verilog05/AGENTS.md`](./basic/Verilog05/AGENTS.md)

---

## 一、 终态全景架构图

```mermaid
flowchart TD
    subgraph S1["1. 芯片工程源码输入 (Chip Repository)"]
        IN_RTL["可综合 RTL (.v / .sv)"]
        IN_DBG["宏控 Debug 与系统调用 ($display / $time / $stop / $readmemh)"]
        IN_NS["其他不可综合语法 (initial / #delay / task / wait / force / specify)"]
        IN_BB["黑箱 IP (仅提供仿真版 .v 或完全无源码空壳)"]
    end

    subgraph S2["2. 多模式自动化翻译引擎 (tranx/)"]
        FE["slang / pyslang 全标准前端 (宏开关 + IEEE 精确位宽/符号推导)"]
        SPLIT["主从文件分离与 IP 识别器\n• 纯硬件 -> <Mod>.lean\n• 不可综合 Debug -> 裁剪或输出伴随 <Mod>Debug.lean\n• 仿真版 IP -> 译为 Lean 模型 | 纯黑箱 IP -> 生成接口骨架"]
    end

    subgraph S3["3. Lean 4 四层正交语义底座 (basic/Verilog05 — 已全部落盘实证)"]
        L1["1) 核心可综合层 (Prelude.lean)\n数据(FourVec/VVal) -> 信号(wire/reg/tri) -> 逻辑(assign/always_*) -> 模块(Module)"]
        L2["2) 系统调用独立层 (SysTasks.lean, 按需导入)\nSysTrace 纯函数日志流 / stopFlag 安全投射 / $readmemh / $time / $strobe"]
        L3["3) 其他不可综合语法独立层 (NonSynth.lean, 按需导入)\nInitMode 双初态 / runClosedLoopTB 反应式闭环 / clockGen / withForce / specifyBlock"]
        L4["4) 伴随挂载与通用黑箱规范 (NonSynth.lean)\nProbedModule + DebugSidecar 伴随分离 | blackBoxStubModule + BlackBoxSpec (不预绑死模板)"]
    end

    subgraph S4["4. 证明求解与跨模块定理积累双库引擎 (融合 CircuitProver 路线)"]
        P_DEC["v05_decide 自动求解器 (C2: 固定位宽控制流与局部小位宽块秒级位爆破)"]
        P_BRI["四态 -> 二值桥接引理 (isTwoState 条件下将 VVal 切片/算术退化至 BitVec/Nat)"]
        P_LIB["模块无关通用硬件定理库 (C3: 分块算术闭合 / 串并移位帧 / 环形 FIFO / 握手反压)"]
        P_GUI[".knowledge/ 证明引导知识库 (记录 RTL 结构触发特征与库定理调用套路)"]
    end

    subgraph S5["5. 翻译核验与流片信任分级门禁 (吸收 arXiv:2612.19369)"]
        V_CO["四态 iverilog 联仿互锁 (#guard 波形 + 控制台日志对齐) & 二值单拍 LRAT 等价证书"]
        V_AU["TrustAudit 签核门禁 (collectAxioms 禁 C0/C1 + 禁 sorry/命题 axiom + 非空真见证 + lean4checker 重放)"]
    end

    IN_RTL & IN_DBG & IN_NS & IN_BB --> FE --> SPLIT
    SPLIT --> L1 & L2 & L3 & L4
    L1 --> P_DEC & P_BRI
    L2 & L3 & L4 --> P_DEC
    P_BRI <--> P_LIB <--> P_GUI
    P_DEC & P_LIB --> V_AU
    SPLIT --> V_CO --> V_AU
```

---

## 二、 各组成部分现状与职责汇总

| 层级 / 子系统 | 关键文件与目录 | 当前状态 | 核心职责 |
| :--- | :--- | :---: | :--- |
| **1) 核心可综合硬件层** | `basic/Verilog05/{Basic, Signal, Logic, Module, ParamGen, Syntax, Tactic, Prelude}.lean` | **已就绪** | 纯净描绘可综合硬件，已通过 `MinimalCases`、`GoldenCases`、`ModuleCases`、`SyntaxTests` 全部验证并入库。 |
| **2) 系统调用层** | [`./basic/Verilog05/SysTasks.lean`](./basic/Verilog05/SysTasks.lean) | **已就绪** | 独立文件承载 `$display`/`$write`/`$strobe`/`$monitor`、`$time`、`$stop`/`$finish`、`$readmemh`/`$readmemb`、`$dumpvars`、`$random`。 |
| **3) 其他不可综合语法与伴随/黑箱层** | [`./basic/Verilog05/NonSynth.lean`](./basic/Verilog05/NonSynth.lean) | **已就绪** | 独立文件承载 `initial`、`runClosedLoopTB`（闭环多拍 `task`/`wait`）、`#delay`/`clockGen`、`force`/`release`、`specify`、伴随 `DebugSidecar` 分离及通用 `BlackBoxSpec`（不预写死 SRAM 等硬核）。 |
| **四文件并行工作流样板与测试总库** | [`./cases/`](./cases/AGENTS.md)（各子集统一设 `rtl / lean_ports / lean_rtl / lean_spec / lean_proof`） | **已就绪** | 旧版单文件 `.lean` 已清空；首发四文件标准样板 `MinVecMaxMerge_*` 已在 `cases/minimal/` 完整跑通并与 `iverilog` 对拍。 |
| **自动化翻译器（`tranx`）** | [`./tranx/`](./tranx/AGENTS.md) | 规划就绪 | 基于 `pyslang` 稳态输出 `<Mod>_Ports`、`<Mod>_Rtl`、`<Mod>_Spec` Virtual Frame 与 `<Mod>_Proof` 锁定签名外壳。 |
| **可复用硬件定理库与信任门禁** | [`./theorems/`](./theorems/AGENTS.md)（Lake 目标 `Verilog05Theorems`）+ [`.knowledge/framework/05-trust-profile-and-reusable-theorems.md`](./.knowledge/framework/05-trust-profile-and-reusable-theorems.md) | **已初始化** | 已落盘 `Theorems_BitSlice`（`generateFold_lane_readback` 等纯 `C3` 通用定理），随后续模块验证渐进扩充并由 `TrustAudit` 执行 `C2–C3` 签核。 |
