# `./cases/minimal/lean_spec/` — 极简验证集 `Lean-SPEC` 规格与分层子定理证明库

本目录是顶层 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "MinimalSpec"` 的源码根目录（`srcDir = "cases/minimal/lean_spec"`），专门演示并验证 **`Lean-RTL`（`def`）与 `Lean-SPEC`（`Inputs → Outputs → Prop`）分离 + 先证辅助小定理再闭合总 `theorem`** 的核心验证范式。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 文件清单与分层定理结构

| 文件 | 对照 `Lean-RTL` / Verilog RTL | 核心内容与证明层次 |
| :--- | :--- | :--- |
| [`./MinVecMaxMergeSpec.lean`](./MinVecMaxMergeSpec.lean) | [`../lean_rtl/MinVecMaxMerge.lean`](../lean_rtl/MinVecMaxMerge.lean)<br>[`../rtl/min_vec_max_merge.v`](../rtl/min_vec_max_merge.v) | **向量逐元素最大值合并规格与任意 `N, ELEM_W` 全参数化 `C3` 纯内核证明**：<br>1. **前置辅助小定理**：单元素比较选择定理 `elem_max_correct`、四态窗口读写无干扰引理 `slice_updateSlice_same`/`slice_updateSlice_disjoint`、直观双元素特例定理 `vec_len2_max_merge_correct`，以及与具体运算解耦的**任意 `N` 通道 `generateFold` 切片读回通用定理 `generateFold_lane_readback`**；<br>2. **`Lean-SPEC` 定义**：`def min_vec_max_merge_spec (N ELEM_W : parameter) (inp : VecMaxIn N ELEM_W) (out : VecMaxOut N ELEM_W) : Prop`；<br>3. **紧随其后的总验证定理**：`theorem min_vec_max_merge_satisfies_spec (N ELEM_W : parameter)`，组合调用上述小定理数行内证毕对任意长度 `N` 与任意位宽 `ELEM_W` 成立（零 `sorry`）。 |
