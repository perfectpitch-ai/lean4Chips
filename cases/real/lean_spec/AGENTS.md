# `./cases/real/lean_spec/` — 真实开源 RTL 模块的 `Lean-SPEC` 规格与验证定理目录

本子目录用于存放与 [`../rtl/`](../rtl/AGENTS.md) 及 [`../lean_rtl/`](../lean_rtl/AGENTS.md) 一一对应的**一句话式 `Lean-SPEC` 规格定义（`Inputs → Outputs → Prop`）**、辅助可复用子定理及最终 `satisfies_spec` 验证定理。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 当前状态与规范约定

1. **当前状态**：本目录按工程重组规划新建（除本导航文件 `AGENTS.md` 外暂为空），相关范式已在 [`../../minimal/lean_spec/MinVecMaxMergeSpec.lean`](../../minimal/lean_spec/MinVecMaxMergeSpec.lean) 中完成完整打样验证。
2. **编写规范**：后续在本目录新增真实模块的规格文件 `<Mod>Spec.lean` 时，须遵循：
   - `Lean-RTL`（位于 `../lean_rtl/`）只负责忠实表达硬件信号映射 `def`（及局部子 `def`）；
   - 本目录文件前置编写可复用的局部/通用辅助小定理，随后给出 `def <mod>_spec (inp : In) (out : Out) : Prop`，并**紧接着该 `def` 之后**编写最终总定理 `theorem <mod>_satisfies_spec : ∀ inp, <mod>_spec inp (<mod>_rtl inp)`（严守零 `sorry` 红线）。
