# `./spgen/` — 结构化 `Spec` 与协同 `Proof` 生成技能目录

本目录存放面向智能体（及子代理）的专用工作流技能定义，用于规范化指导 LLM 在 `PPTV2L` 四文件并行架构（`_Ports` / `_Rtl` / `_Spec` / `_Proof` + `../theorems/`）下产出结构化规格文件与零作弊形式化证明。

上级入口：[`../AGENTS.md`](../AGENTS.md) | 关联工作流文档：[`../.knowledge/framework/06-four-stage-parallel-workflow.md`](../.knowledge/framework/06-four-stage-parallel-workflow.md)

---

## 目录文件清单

| 文件 | 作用说明 |
| :--- | :--- |
| [`./AGENTS.md`](./AGENTS.md) | 本目录的导航入口与职责说明。 |
| [`./skill.md`](./skill.md) | **`spgen` 核心工作流 Skill 定义**：完整规定两阶段盲写/只读隔离协议、`Verilog05` 底座核心类型与算子速查手册、`<Mod>_Spec.lean` 的 5 条受约束范式与 4 类标准句式模板、`<Mod>_Proof.lean` 的锁定签名外壳与 5 大实战证明/避坑套路，以及 RTL vs SPEC 冲突时的反例提取与证伪流程。 |
