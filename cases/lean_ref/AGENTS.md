# `./cases/lean_ref/` — Phase 6 开源黄金 Verilog 用例高可读 Lean 4 参考集与形式化验证库

本子目录是 Lake 构建目标 **`GoldenCases`** 的源码根目录（`srcDir = "cases/lean_ref"`），存放对 [`../verilog/`](../verilog/AGENTS.md) 全部 **10 个开源黄金可综合 Verilog-2005 模块**的高可读 Lean 4 对译模型、**零 `sorry` 功能规格形式化定理证明**，以及与 `iverilog -g2005` 严格互锁的编译期联合仿真测试台。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 目录内容与子目录索引

| 路径 | 类型 | 内容说明 |
| :--- | :---: | :--- |
| [`./GoldenCases/`](./GoldenCases/) | 子目录（见 [`./GoldenCases/AGENTS.md`](./GoldenCases/AGENTS.md)） | **10 个黄金开源模块的 Lean 4 模型 + 26 条核心功能规格形式化证明定理 + 编译期联合仿真校验模块 `CoSimCheck.lean`**（全部基于 `import Verilog05.Prelude` + `open Verilog05` 与 `v05_decide` 策略构建）。 |
| [`./tb_golden_cosim.v`](./tb_golden_cosim.v) | `iverilog` 自检测试台 | 在 `iverilog -g2005 -Wall` 下驱动 `../verilog/*.v` 全部 10 个原始开源模块（含 `uart_tx → uart_rx` 跨 92 个时钟周期的 8N1 真实串行环回测试与 `serv_bufreg` 上电 `'bx` 自清零测试），输出 `err_cnt=0`，并与 [`./GoldenCases/CoSimCheck.lean`](./GoldenCases/CoSimCheck.lean) 逐拍逐比特互锁。 |
