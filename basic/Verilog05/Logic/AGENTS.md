# `./basic/Verilog05/Logic/` — Layer 3 组合逻辑与时序逻辑语义映射

本子目录基于 `Verilog05.Signal`（`wire` / `reg`）实现“逻辑即信号到信号的映射——组合逻辑不改周期（`t ↦ t`），时序逻辑推进周期（`t ↦ t + 1`）”。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 模块文件索引

| 文件 | 实现状态 | 核心职责与导出符号 |
| :--- | :---: | :--- |
| [`./Combinational.lean`](./Combinational.lean) | 已完成 | **组合逻辑映射（零周期延迟）**：多变量同步四态合并类型类 `MuxMergeable`（支持单值与多 `reg` 元组）、连续赋值 **`assign`**（含 `assign_same_cycle` 定理）、组合过程块 **`always_star`** / **`always_comb`**、硬件四态分支 **`vif`** / **`vcase`** / **`vcasez`** / **`vcasex`**（采用字段级 `bmux`/`bif` 原生兼容 `bv_decide`）、带 `integer` 索引的有界循环 **`vfor`**、固定次数循环 **`vrepeat`**、带 `genvar` 索引的生成组合子 **`generateFor`** / **`generateFold`** 以及多驱动三态总线 **`triBus`**。 |
| [`./Sequential.lean`](./Sequential.lean) | 已完成 | **时序逻辑映射（跨周期推进 `+1`）**：寄存器默认上电全 `'bx` 初态类型类 `HasInitX`、同步上升/下降沿过程块 **`always_posedge`** / **`always_negedge`**、异步高/低有效复位过程块 **`always_posedge_rst`** / **`always_posedge_rstn`**（精确支持第 `0` 拍与运行中途即时异步复位）、支持无符号与有符号负越界安全保护（`addrNonNeg`）的二维同步存储阵列 **`RegMem`**，以及无限周期时序归纳证明核心定理 **`always_posedge_invariant`**。 |
