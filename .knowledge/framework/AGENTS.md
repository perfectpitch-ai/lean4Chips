# `.knowledge/framework/` — `Verilog05` Lean 4 语义底座参考手册

本子目录归档了 `PPTV2L` 已落盘并通过全部 5 个极简模块、10 个开源黄金对照模型（`GoldenCases` + `iverilog -g2005` 零误差联合仿真）以及 11 个自顶向下全栈信号级模块（`ModuleCases`，含层次化 `UartLoopback`）严格核验的 **`Verilog05` Lean 4 语义底座（[`../../basic/Verilog05/`](../../basic/Verilog05/)）** 技术手册、高可读翻译范式与自动化证明秘籍。

上级入口：[`../AGENTS.md`](../AGENTS.md) | 底座代码目录：[`../../basic/AGENTS.md`](../../basic/AGENTS.md)

---

## 文件索引与阅读指南

1. [`01-type-hierarchy-and-fourstate-core.md`](./01-type-hierarchy-and-fourstate-core.md) — **`Verilog05` 分层类型架构、四态双平面编码与核心 API 手册**
   - 详解 `Logic4` → `FourVec w`（双 `BitVec w` 无冗余双射 `(val, xz)` 编码）→ `VVal s w`（符号标签与上下文位宽规则）→ `Signal`（`wire`/`uwire`/`tri`/`reg`）→ `Logic`（`assign`、`always_star`、`always_posedge`、`always_posedge_rst`/`rstn`、`RegMem`）→ `Module`（顶层信号束 `Module InPorts OutPorts`、`Module.instantiate`、`portWire`，以及参考状态机 `VModule`、`MooreModule`、`portConn`、`UnpackedArray`）的完整五层架构与接口签名。
2. [`02-readable-translation-idioms.md`](./02-readable-translation-idioms.md) — **高可读 Verilog → Lean 4 翻译范式与真实开源 RTL 避坑指南（翻译器与智能体必读）**
   - 收录贴近 Verilog 原貌的 `Verilog05.Syntax` 记号（`c ?ᵥ t : f`、`x⟦hi : lo⟧`、`x⟦k⟧`、`x⟦base +: w⟧`、`==ᵥ`、`&&ᵥ`、`repBit`、`splitHiLo`、`add3Ctx`）对照表，以及在 10 个黄金开源模块中实测总结的 **6 大高危 RTL 语义陷阱与标准翻译解法**。
3. [`03-verification-and-v05-decide-recipes.md`](./03-verification-and-v05-decide-recipes.md) — **`v05_decide` 自动化证明策略原理、Lean 4.37.0 `bv_decide` 兼容性铁律与验证模板**
   - 详述 `v05_decide [mod_def]` 的内部机制、避免 `dsimp` 将符号移位展开为 `.toNat` 的关键规则、`DiscrTree` `no_index` 索引技巧，以及纯组合完备等价、多拍流水事务、串行帧移位与无限周期归纳不变式（`VModule.invariant`）的标准证明模板。

## 子目录情况

当前目录下无更深层子目录。当 [`../../basic/Verilog05/`](../../basic/Verilog05/) 的公共类型、组合子、语法记号或证明策略发生核心变更时，必须同步更新本目录对应文档与本 `AGENTS.md`。
