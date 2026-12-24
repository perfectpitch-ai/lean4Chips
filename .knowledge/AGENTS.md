# `.knowledge/` — PPTV2L 核心领域知识内核

本目录存放 `PPTV2L`（Verilog/SystemVerilog → Lean 4 形式化验证翻译器）的**外部官方规范查询入口**与**深度领域知识内核**，供参与语义底座开发、前端解析、参数展开（Elaboration）、代码生成与定理证明自动化的智能体按需查阅。

上级入口：[`../AGENTS.md`](../AGENTS.md) | 现行研发路线图：[`../plans.md`](../plans.md)

---

## 1. 子目录导航与职责边界

按照根 [`../AGENTS.md`](../AGENTS.md) 规定的链式治理协议，本目录按职责划分为三个子目录，所有外部规范查询链接与具体技术细节均归档在对应子目录中：

| 子目录 | 入口文件 | 目录作用与收录内容 |
| :--- | :--- | :--- |
| [`./verilog/`](./verilog/) | [`./verilog/AGENTS.md`](./verilog/AGENTS.md) | **源语言规范核**：收录 **Verilog / SystemVerilog 官方 IEEE 标准与开源语法库查询地址**、`Verilog-2005` 选型依据、可流片可综合 RTL 子集边界、精确位宽/符号传播法则及事件调度收敛条件。 |
| [`./lean4/`](./lean4/) | [`./lean4/AGENTS.md`](./lean4/AGENTS.md) | **目标语言规范核**：收录 **Lean 4 任意指定版本（`<X.Y.Z>`）官方规范/源码查询方法与经典教材链接**、版本锁定机制、`Init.Data.BitVec` 全量精确 API 手册及 `bv_decide` / `grind` 证明自动化体系。 |
| [`./mapping/`](./mapping/) | [`./mapping/AGENTS.md`](./mapping/AGENTS.md) | **双边语义映射核**：收录 `Verilog-2005 -> Lean 4` 架构与模块状态机契约、两遍式表达式位宽/符号推导算法、全运算符对照表、过程块纯函数化规约算法、预处理/Elaboration 边界及端到端证明范例。 |
| [`./framework/`](./framework/) | [`./framework/AGENTS.md`](./framework/AGENTS.md) | **`Verilog05` 已实现底座、非可综合扩展与可信证明知识核**：收录 [`../basic/Verilog05/`](../basic/Verilog05/) 核心五层 API、高可读对译记号与 6 大 RTL 避坑准则、`v05_decide` 证明模板、独立系统调用与非可综合语法层（`SysTasks` / `NonSynth` / 伴随 Debug 文件分离 / 通用黑箱桩），以及融合 `C0–C3` 信任分级审计与可复用通用硬件定理双库体系的方法论指南。 |

---

## 2. 查阅与维护准则

1. **按需深入**：查源语言标准与语法去 [`./verilog/AGENTS.md`](./verilog/AGENTS.md)；查特定版本 Lean 4 文档与 `BitVec`/Tactic 去 [`./lean4/AGENTS.md`](./lean4/AGENTS.md)；查通用翻译算法与预处理边界去 [`./mapping/AGENTS.md`](./mapping/AGENTS.md)；查已落盘的 `Verilog05` 框架用法、高可读语法糖与 `v05_decide` 证明秘籍去 [`./framework/AGENTS.md`](./framework/AGENTS.md)。
2. **变更同步**：当 [`../plans.md`](../plans.md) 中的 Lean 4 语义底座（如四态数据类型、信号流类型、模块组合子）在开发过程中确定了新的核心接口或修订了映射约定，必须同步更新对应子目录的知识文件及该子目录的 `AGENTS.md`。
