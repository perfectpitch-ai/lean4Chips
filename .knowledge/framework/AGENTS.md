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
4. [`04-systasks-nonsynth-and-sidecars.md`](./04-systasks-nonsynth-and-sidecars.md) — **系统调用层（`SysTasks`）、不可综合语法层（`NonSynth`）、伴随 Debug 文件分离与黑箱 IP 规范手册**
   - 详述四层正交解耦结构（`1) 数据→信号→逻辑→模块` 纯核 + `2) 系统调用` + `3) 其他不可综合语法` + `4) 伴随分离与通用黑箱桩`）、`SysTrace` 分层事件渲染与 `$stop` 安全断言升格、`runClosedLoopTB` 闭环反应式 Testbench 驱动、Postponed 区 `$strobe` 采样规则及黑箱 `BlackBoxSpec` 用法。
5. [`05-trust-profile-and-reusable-theorems.md`](./05-trust-profile-and-reusable-theorems.md) — **Lean 4 硬件证明信任分级框架（`C0–C3 × M/T/A`）与可复用通用硬件定理双库指南**
   - 整合 `arXiv:2612.19369`（信任边界审计、禁用命题 `axiom`、强制非空真见证、`lean4checker` 重放与 LRAT 翻译等价证书）与 `arXiv:2607.27259`（`CircuitProver` 模块无关通用硬件定理库 + `.knowledge/` 证明引导双库协同及四态→二值桥接机制）。
6. [`06-four-stage-parallel-workflow.md`](./06-four-stage-parallel-workflow.md) — **四文件并行解耦验证工作流标准规范（`_Ports` / `_Rtl` / `_Spec` / `_Proof` + `./theorems/`）**
   - 规定每个硬件模块统一拆分为 `<Mod>_Ports.lean`（参数与端口唯一契约）、`<Mod>_Rtl.lean`（纯硬件 `def rtl`）、`<Mod>_Spec.lean`（`valid_params / assume_env / spec` 三槽位盲写填空）与 `<Mod>_Proof.lean`（翻译器稳态生成锁定 `env_realizable` 与 `satisfies_spec` 签名外壳 + 受限证明填空）的全并行防作弊标准流程。

## 子目录情况

当前目录下无更深层子目录。当 [`../../basic/Verilog05/`](../../basic/Verilog05/) 的公共类型、组合子、语法记号或证明策略发生核心变更时，必须同步更新本目录对应文档与本 `AGENTS.md`。
