# `./cases/lean/` — 以 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 验证库

本子目录是顶层 [`../../lakefile.toml`](../../lakefile.toml) 中 `[[lean_lib]] name = "ModuleCases"` 的源码根目录（`srcDir = "cases/lean"`），与 [`../verilog/`](../verilog/AGENTS.md)（10 个原始开源 `.v` 黄金 RTL）及 [`../lean_ref/`](../lean_ref/AGENTS.md)（`GoldenCases` 单拍状态机参照库）平级并列。

不同于仅测试底层 `VVal` 算子的单拍状态机参照库，本目录下的模型**严格按照 `PPTV2L` 自顶向下框架链条构建**：
1. 顶层统一由第 4 层 **`Module InPorts OutPorts`** 实例化（支持 `Module.instantiate` 层次化子模块例化与调用 `assign` 的 `portWire` 端口适配）；
2. 所有输入输出端口及内部节点均使用第 2 层原名信号类型（**`wire`**、**`uwire`**、**`reg`**）；
3. 组合逻辑与时序逻辑均显式调用第 3 层原语（**`assign`**、**`always_star`**、**`always_posedge`**、**`always_posedge_rst`**、`vfor`、`generateFold`、`generateIf`）；
4. 每个模块均同时完成了**纯端口信号级跨周期黑盒形式化定理证明**与**同 `GoldenCases` 在无限时钟周期 `∀ t : Nat` 上的全轨迹等价证明**（零 `sorry`）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引

| 子目录 | 入口文件 | 说明 |
| :--- | :--- | :--- |
| [`./ModuleCases/`](./ModuleCases/) | [`./ModuleCases/AGENTS.md`](./ModuleCases/AGENTS.md) | 存放全部 10 个开源 RTL 模块的 `Module` 顶层实例化模型、1 个跨模块嵌套环回集成模块 `UartLoopback.lean` 及对应黑盒时序定理与 Golden 全轨迹等价证明。 |
