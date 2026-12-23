# `./cases/syntax_tests/lean/` — `SyntaxTests` Lean 4 顶层源码根

本子目录为 [../../../lakefile.toml](../../../lakefile.toml) 中 `[[lean_lib]] name = "SyntaxTests"` 的 `srcDir`，承载 6 个极端语法测试模块的 Lean 4 全栈 `Module` 对译实现与形式化证明。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引

| 子目录 | 入口文件 | 说明 |
| :--- | :--- | :--- |
| [`./SyntaxTests/`](./SyntaxTests/) | [`./SyntaxTests/AGENTS.md`](./SyntaxTests/AGENTS.md) | 存放与 [`../verilog/`](../verilog/) 一一对应、带有 `[S1]..[S11]` 逐句对齐锚点的 6 个 `.lean` 模块与 12 条零 `sorry` 形式化规格定理。 |
