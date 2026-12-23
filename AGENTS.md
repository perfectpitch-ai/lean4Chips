# AGENTS.md — PPTV2L 智能体总入口与治理总纲

本文件是智能体（Agents）理解、开发与维护 **PPTV2L** 项目的**顶层概要与导航枢纽**。根 `AGENTS.md` 仅保留全局概要、目录治理规则与一级指引；具体的语言规范链接、领域知识细节及各模块内部说明均下沉在对应子目录的 `AGENTS.md` 中。

---

## 1. 项目概要

- **项目定位**：**PPTV2L** 是由 PPT 公司支持的 `Verilog / SystemVerilog → Lean 4` 形式化验证工具，终极目标是支撑**可流片芯片级 RTL**（同时涵盖 `.v` 与 `.sv`）的形式化验证。
- **当前阶段基准**：
  - 源语言起步标准：**`IEEE Std 1364-2005`（Verilog-2005）可综合同步 RTL 子集**（Lean 侧统一归入命名空间 **`Verilog05`**，保留 `wire`、`uwire`、`tri`、`reg`、`integer`、`genvar`、`parameter`、`localparam` 等原名）；
  - 目标语言基准：**Lean 4 稳定版**（工程由 `lean-toolchain` 锁定为 `v4.37.0`，部署文档见 [`./README.md`](./README.md)）；
  - 当前进展：**已完成 [`./plans.md`](./plans.md) 中的 Phase 0–6 全部底座建设与黄金测例形式化实证**（覆盖四态数据运算基座、原名信号类型、组合/时序逻辑、模块层次化嵌套、参数/生成块语法、高可读 Verilog 风格记号、`v05_decide` 自动证明策略、5 组极简对照模块及全部 **10 个开源黄金 Verilog 模块**的零 `sorry` 功能等价证明与 `iverilog` 零误差联合仿真），并在 [`./tranx/`](./tranx/) 完成了自动化翻译器本体的深度调研与架构实施计划。

---

## 2. `AGENTS.md` 链式导航与变更同步铁律（强制规范）

本项目以各级目录的 `AGENTS.md` 串联全工程上下文，所有智能体必须严格遵守以下四条规则：

1. **自顶向下阅读协议**：
   - 需要系统了解本项目时，**必须从本根目录 `./AGENTS.md` 开始**，通过下方索引表**逐层进入子目录阅读其 `AGENTS.md`**，再按子目录指引查阅具体源码或知识文档。
2. **全子目录覆盖不变式**：
   - `./PPTV2L` 下的**每一个项目子目录（含隐藏知识目录 `./.knowledge/`；仅排除 `.git/`、`.lake/`、`__pycache__/` 等工具自动生成的内部元数据与构建缓存目录）都必须包含一个 `AGENTS.md`**，用于清晰描述该子目录的**作用（核心职责定位）**与**内容（模块/文件构成及下级子目录索引）**。新建任何项目子目录时，必须同步创建其 `AGENTS.md` 并登记到父目录 `AGENTS.md` 中。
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
| [`./plans.md`](./plans.md) | **现行全局研发计划**：Phase 0–6 `Verilog2Lean` 语义底座构建与核验实施路线图。 |
| [`./lean-toolchain`](./lean-toolchain) | 锁定当前工程使用的 Lean 4 编译器版本（`leanprover/lean4:v4.37.0`）。 |
| [`./lakefile.toml`](./lakefile.toml) | Lean 4 Lake 顶层构建配置（包含核心底座库 `Verilog05Basic`、极简对照集 `MinimalCases`、黄金参照集 `GoldenCases`、全框架自顶向下 `Module` 验证集 `ModuleCases` 以及极端语法压力测试集 `SyntaxTests`）。 |

### 3.2 一级子目录链条索引
| 子目录路径 | 子目录入口 | 目录作用概要（详细内容与规范链接请进入子目录查阅） |
| :--- | :--- | :--- |
| [`./.knowledge/`](./.knowledge/) | [`./.knowledge/AGENTS.md`](./.knowledge/AGENTS.md) | **领域规范与知识内核总目录**：下辖 `verilog/`（Verilog-2005 / SV 标准链接与求值语义）、`lean4/`（指定版本 Lean 4 规范查询、教材链接、`BitVec` 与证明自动化手册）、`mapping/`（双边语义映射、过程块规约与预处理/Elaboration 边界）及 `framework/`（已落盘的 `Verilog05` 底座架构、高可读翻译范式与 `v05_decide` 证明手册）。 |
| [`./basic/`](./basic/) | [`./basic/AGENTS.md`](./basic/AGENTS.md) | **`Verilog05` 核心语义底座库（Lake 目标 `Verilog05Basic`）**：完整涵盖四态数据与全套运算符（`Basic`）、原名离散周期信号流 `wire`/`uwire`/`tri`/`reg`（`Signal`）、组合与时序逻辑（`Logic`）、模块嵌套与端口适配（`Module`）、参数与生成块（`ParamGen`）、高可读 Verilog 语法记号（`Syntax`）及一键自动证明策略 `v05_decide`（`Tactic` / `Prelude`）。 |
| [`./cases/`](./cases/) | [`./cases/AGENTS.md`](./cases/AGENTS.md) | **基准测试与形式化对照验证用例库**：下辖 `verilog/`（Phase 0 10 个开源可综合 `.v` 黄金用例）、`minimal/`（5 组极简 `.v ↔ .lean` 对照模块）、`lean_ref/`（`GoldenCases` 参照集与 `iverilog` 联合仿真）、`lean/`（Lake 目标 `ModuleCases`：全部 10 个开源 RTL 模块及嵌套环回的全栈 `Module` 验证）以及 **`syntax_tests/`（Lake 目标 `SyntaxTests`：6 组专门覆盖极端 Verilog-2005 语法特性的压力测试 `.v ↔ .lean` 模块、形式化证明与双栏逐句对照网页）**。 |
| [`./tranx/`](./tranx/) | [`./tranx/AGENTS.md`](./tranx/AGENTS.md) | **自动化翻译器引擎目录**：收录对平级参考仓库 `~/sparkle` 与国内外相关工具/论文的源码级调研对比，以及 `slang/pyslang → V2L-HIR/SIR → Verilog05 Lean + CoSim` 自动化翻译器架构与分阶段实施计划（[`./tranx/plans.md`](./tranx/plans.md)）。 |
