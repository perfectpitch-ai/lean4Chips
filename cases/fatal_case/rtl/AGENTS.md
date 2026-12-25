# `./cases/fatal_case/rtl/` — 故意植入逻辑缺陷的负面测试 Verilog 源码

上级入口：[`../AGENTS.md`](../AGENTS.md)

- [`./fatal_vec_add.v`](./fatal_vec_add.v)：设计意图为 1 周期延迟向量加法器，但在非复位分支故意误写为 `y <= a - b;`。
