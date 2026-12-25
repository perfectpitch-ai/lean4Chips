# AGENTS.md — PPTV2L 智能体总入口与治理总纲

本文件是智能体（Agents）理解、开发与维护 **PPTV2L** 项目的**顶层概要与导航枢纽**。根 `AGENTS.md` 仅保留全局概要、目录治理规则与一级指引；具体的语言规范链接、领域知识细节及各模块内部说明均下沉在对应子目录的 `AGENTS.md` 中。

---

## 1. 项目概要

- **项目定位**：**PPTV2L** 是由 PPT 公司支持的 `Verilog / SystemVerilog → Lean 4` 形式化验证工具，终极目标是支撑**可流片芯片级 RTL**（同时涵盖 `.v` 与 `.sv`）的形式化验证。
- **当前阶段基准**：
  - 源语言标准：**`IEEE Std 1364-2005`（Verilog-2005）** 起步，采用**“纯可综合 RTL 核心层 + 调试断言 / 不可综合仿真 / 黑箱 IP 正交分层扩展”**架构（Lean 侧统一归入命名空间 **`Verilog05`**，保留 `wire`、`uwire`、`tri`、`reg`、`integer`、`genvar`、`parameter`、`localparam` 等原名），后续平滑扩展至 SystemVerilog（`.sv` + SVA）；
  - 目标语言基准：**Lean 4 稳定版**（工程由 `lean-toolchain` 锁定为 `v4.37.0`，部署文档见 [`./README.md`](./README.md)）；
  - 当前进展：**已完成 `Verilog05` 全栈底座（`Prelude` + `SysTasks` + `NonSynth`）与顶层公共可复用定理库 [`./theorems/`](./theorems/AGENTS.md) 建设，全面切换至“四文件并行解耦验证工作流（`_Ports` / `_Rtl` / `_Spec` / `_Proof`）”**（详见 [`./.knowledge/framework/06-four-stage-parallel-workflow.md`](./.knowledge/framework/06-four-stage-parallel-workflow.md)），并在 [`./cases/minimal/`](./cases/minimal/AGENTS.md)（`MinVecMaxMerge`）与 [`./cases/real/`](./cases/real/AGENTS.md)（全部 10 个真实流片级开源模块，共 40 个文件）中 100% 跑通零 `sorry` 验证。

---

## 2. `AGENTS.md` 链式导航与变更同步铁律（强制规范）

本项目以各级目录的 `AGENTS.md` 串联全工程上下文，所有智能体必须严格遵守以下四条规则：

1. **自顶向下阅读协议**：
   - 需要系统了解本项目时，**必须从本根目录 `./AGENTS.md` 开始**，通过下方索引表**逐层进入子目录阅读其 `AGENTS.md`**，再按子目录指引查阅具体源码或知识文档。
2. **全子目录覆盖不变式**：
   - `./PPTV2L` 下的**每一个项目子目录（含隐藏知识目录 `./.knowledge/` 与本地审查目录 `./.review/`；仅排除 `.git/`、`.lake/`、`__pycache__/` 等工具自动生成的内部元数据与构建缓存目录）都必须包含一个 `AGENTS.md`**，用于清晰描述该子目录的**作用（核心职责定位）**与**内容（模块/文件构成及下级子目录索引）**。新建任何项目子目录时，必须同步创建其 `AGENTS.md` 并登记到父目录 `AGENTS.md` 中。
3. **核心功能变更同步更新规则（核心铁律）**：
   - **代码/文档改动必须与 `AGENTS.md` 同步演进**：如果某次改动使得某个子目录的核心功能、模块边界、对外接口或文件构成发生了改变（例如：修改了 `basic/` 下的某个基础模块导致 `basic/` 的职责或内容变化时），执行改动的智能体**必须在同一次任务中同步更新 `basic/AGENTS.md`**（及受影响的下级目录 `AGENTS.md`）。
   - 若子目录的职责变化进一步影响了父目录对该子目录的定位描述（或涉及子目录的新增、重命名、拆分与删除），还必须向上级目录的 `AGENTS.md` 级联更新，严禁代码实现与 `AGENTS.md` 描述脱节。
4. **代码注释语言约定**：
   - **`.v` / `.sv` 基准用例文件**：关键结构与语句旁使用简短英文标签注释，以便与翻译后的 Lean 代码逐块对照；
   - **`.lean` 代码文件**：所有自有模块说明、文档注释（`/-- ... -/`）与关键行内注释**统一使用中文**（仅从对应 Verilog 原样搬运过来用于标注意义对照的注释或源码片段保留原英文）。

---

## 3. 根目录核心文件与一级子目录指引

### 3.1 根目录核心文件
| 文件路径 | 文件作用 |
| :--- | :--- |
| [`./README.md`](./README.md) | 项目简介与本机开发环境（Miniconda Python 3.10、`iverilog 12.0`、`Lean 4.37.0`）部署指南。 |
| [`./plans.md`](./plans.md) | **现行全局研发计划**：包含已完成的 Phase 0–6 可综合 `Verilog05` 语义底座归档，以及融合信任边界加固机制（`arXiv:2612.19369v1`）的 **Phase 7–11 第二阶段扩展路线图**（`Debug` 调试断言层、`Sim` 不可综合仿真层、`BlackBox` 黑箱 IP 双轨契约层、`Algebra` 宽算术代数退化层与 `TrustAudit` 签核门禁）。 |
| [`./framework_blueprint.md`](./framework_blueprint.md) | **PPTV2L 终态全栈框架蓝图汇报**：汇总全部阶段落地并融入可信证明边界（`C2–C3` 审计、非空真见证、LRAT 等价证书、宽算术代数切点）后的完整目标架构图（Mermaid）与各子系统职责全景说明。 |
| [`./lean-toolchain`](./lean-toolchain) | 锁定当前工程使用的 Lean 4 编译器版本（`leanprover/lean4:v4.37.0`）。 |
| [`./lakefile.toml`](./lakefile.toml) | Lean 4 Lake 顶层构建配置（包含 `Verilog05Basic`、`Verilog05Theorems`、极简样板 `Minimal{Ports,Rtl,Spec,Proof}`、10 个真实流片级开源测例 `Real{Ports,Rtl,Spec,Proof}` 以及负面拦截/证伪测例 `Fatal{Ports,Rtl,Spec,Disproof}` 与 `FatalProof`）。 |

### 3.2 一级子目录链条索引
| 子目录路径 | 子目录入口 | 目录作用概要（详细内容与规范链接请进入子目录查阅） |
| :--- | :--- | :--- |
| [`./.knowledge/`](./.knowledge/) | [`./.knowledge/AGENTS.md`](./.knowledge/AGENTS.md) | **领域规范与知识内核总目录**：下辖 `verilog/`（Verilog-2005 / SV 标准链接与求值语义）、`lean4/`（指定版本 Lean 4 规范查询、教材链接、`BitVec` 与证明自动化手册）、`mapping/`（双边语义映射、过程块规约与预处理/Elaboration 边界）及 `framework/`（已落盘的 `Verilog05` 底座架构、高可读翻译范式与 `v05_decide` 证明手册）。 |
| [`./basic/`](./basic/) | [`./basic/AGENTS.md`](./basic/AGENTS.md) | **`Verilog05` 语义底座库（Lake 目标 `Verilog05Basic`）**：纯可综合入口 `Prelude` 完整涵盖 `1) 数据 → 信号 → 逻辑 → 模块`、`Syntax` 与 `v05_decide`；独立按需导入文件 `SysTasks` 与 `NonSynth` 完整涵盖 `2) 系统调用`、`3) 其他不可综合语法`、伴随 Debug 分文件挂载（`DebugSidecar`）与通用黑箱 IP 空壳/规格约定（`BlackBoxSpec`）。 |
| [`./theorems/`](./theorems/) | [`./theorems/AGENTS.md`](./theorems/AGENTS.md) | **跨模块可复用通用硬件定理库（Lake 目标 `Verilog05Theorems`）**：存放脱离具体模块名的纯内核 `C3` 通用硬件/算术/位切片定理（如 `Theorems_BitSlice.generateFold_lane_readback`），供全芯片 `lean_proof/` 按需查阅与渐进沉淀。 |
| [`./cases/`](./cases/) | [`./cases/AGENTS.md`](./cases/AGENTS.md) | **基准测试、语法压测、真实模块与负面缺陷拦截总库**：划分为 `minimal/`、`real/`、`syntax_tests/`、`fatal_case/` 四大一级子目录；每个一级子目录下统一设 `rtl/`、`lean_ports/`、`lean_rtl/`、`lean_spec/`、`lean_proof/` 五个标准子目录。 |
| [`./tranx/`](./tranx/) | [`./tranx/AGENTS.md`](./tranx/AGENTS.md) | **自动化翻译器引擎目录**：收录对平级参考仓库 `~/sparkle` 与国内外相关工具/论文的源码级调研对比，以及支持 `strict-rtl` / `rtl-debug` / `sim-behavioral` / `blackbox-ip` **四模式分级编译**的 `slang/pyslang → V2L-HIR/SIR → Verilog05 Lean + Contract + CoSim` 自动化翻译器架构与实施计划（[`./tranx/plans.md`](./tranx/plans.md)）。 |
| [`./spgen/`](./spgen/) | [`./spgen/AGENTS.md`](./spgen/AGENTS.md) | **结构化 `Spec` 与协同 `Proof` 生成技能目录**：承载指导智能体/子代理按受约束标准句式盲写 `<Mod>_Spec.lean`、并在锁定定理签名与只读隔离下协同完成 `<Mod>_Proof.lean`（或反例证伪）的工作流技能 [`./spgen/skill.md`](./spgen/skill.md)。 |
| [`./.review/`](./.review/) | [`./.review/AGENTS.md`](./.review/AGENTS.md) | **本地逐级代码审查目录（已配置 `.gitignore`）**：定义三维逐目录逐文件代码复查工作流（代码逻辑验证 `a` > 可读性验证 `c` > 事实验证警告 `b`）及按源码树镜像组织的 `self.review.md` 审查报告库。 |
