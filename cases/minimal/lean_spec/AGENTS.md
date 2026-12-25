# `./cases/minimal/lean_spec/` — 极简验证集纯规格定义目录（`MinimalSpec`）

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "MinimalSpec"` 的源码根，仅依赖 [`../lean_ports/`](../lean_ports/AGENTS.md)（严禁依赖 `lean_rtl`），统一暴露 `valid_params`、`assume_env`、`spec` 三个标准规格接口。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 已落盘文件

- [`./MinSeqCounter_Spec.lean`](./MinSeqCounter_Spec.lean)：定义 `MinSeqCounter` 的 `valid_params`（`p.WIDTH = 4`）、全周期二值输入前提 `assume_env` 与同步复位/并行加载/上限饱和计数规格 `spec`。
- [`./MinVecMaxMerge_Spec.lean`](./MinVecMaxMerge_Spec.lean)：定义 `MinVecMaxMerge` 的 `valid_params`、二值输入前提 `assume_env` 与逐通道最大值规格 `spec`。
