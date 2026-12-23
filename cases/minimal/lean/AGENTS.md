# `./cases/minimal/lean/` — 极简验证集 Lake 源码根目录

本目录是顶层 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "MinimalCases"` 的源码根目录（`srcDir = "cases/minimal/lean"`）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引

| 子目录 | 入口文件 | 说明 |
| :--- | :--- | :--- |
| [`./MinimalCases/`](./MinimalCases/) | [`./MinimalCases/AGENTS.md`](./MinimalCases/AGENTS.md) | 存放与 [`../verilog/`](../verilog/AGENTS.md) 5 个极简 `.v` 模块一一对应的 Lean 4 模型、多周期波形 `#eval` 输出与形式化证明。 |
