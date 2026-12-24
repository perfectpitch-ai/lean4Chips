# `./cases/real/` — 开源真实流片级 RTL 基准用例集（`rtl` / `lean_rtl` / `lean_spec`）

本目录收纳源自 `olofk/serv`、`alexforencich/verilog-axis` 与 `alexforencich/verilog-uart` 的 **10 个真实可综合开源 Verilog-2005 模块**（加 1 个跨模块嵌套环回集成模块），严格按**“`rtl` 原始硬件源码 ↔ `lean_rtl` 扁平化纯硬件映射定义 ↔ `lean_spec` 形式化规格与等价验证”**三目录标准范式组织。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引与职责边界

| 子目录 | 入口文件 | 作用与收录内容 |
| :--- | :--- | :--- |
| [`./rtl/`](./rtl/) | [`./rtl/AGENTS.md`](./rtl/AGENTS.md) | **真实开源 Verilog-2005 RTL 源码集**：存放 10 个配有结构化英文对照标签注释、单文件独立可综合（`iverilog -g2005 -Wall` 零警告）的 `.v` 模块（60–142 行）。 |
| [`./lean_rtl/`](./lean_rtl/) | [`./lean_rtl/AGENTS.md`](./lean_rtl/AGENTS.md) | **扁平化 `Lean-RTL` 自顶向下 `Module` 硬件模型库（Lake 目标 `ModuleCases`）**：直接平铺存放按 `Module → Logic → Signal → Basic` 全链路构建的全部 10 个开源 RTL 模块与 `UartLoopback` 父子嵌套模块（零 `sorry`）。 |
| [`./lean_spec/`](./lean_spec/) | [`./lean_spec/AGENTS.md`](./lean_spec/AGENTS.md) | **`Lean-SPEC` 形式化规格与等价证明目录（预留推进）**：当前为空目录骨架，用于后续按 `Lean-RTL (def) + Lean-SPEC (Inputs → Outputs → Prop) + 外置验证 theorem` 统一范式迁入/新建真实模块的顶层功能规格与可复用子定理证明。 |
