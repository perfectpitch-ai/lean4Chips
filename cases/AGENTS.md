# `./cases/` — PPTV2L 基准测试、语法压测与形式化验证用例总库

本目录存放 `PPTV2L` 各研发阶段的 Verilog-2005 基准模块与 Lean 4 全并行验证套件，划分为 **`minimal`**、**`real`** 与 **`syntax_tests`** 三大一级子目录。

**统一五目录标准结构**：每个一级子目录下统一设以下五个标准子目录（详见工作流规范 [`../.knowledge/framework/06-four-stage-parallel-workflow.md`](../.knowledge/framework/06-four-stage-parallel-workflow.md)）：
- `rtl/`：原始 Verilog-2005（`.v`）源码及配套 `iverilog` 测试台；
- `lean_ports/`：`<Mod>_Ports.lean` —— 翻译器自模块头部自动提取的 `Params`、`InputPorts`、`OutputPorts` 唯一公共契约；
- `lean_rtl/`：`<Mod>_Rtl.lean` —— 翻译器自动生成的纯硬件实现 `def rtl`（零规格、零定理）；
- `lean_spec/`：`<Mod>_Spec.lean` —— 翻译器预生成 Virtual Frame 签名壳、由 SPEC-LLM 盲写填空的 `valid_params` / `assume_env` / `spec`；
- `lean_proof/`：`<Mod>_Proof.lean` —— 翻译器稳态生成锁定 `env_realizable` 与 `satisfies_spec` 定理签名、结合 [`../theorems/`](../theorems/AGENTS.md) 闭合证明的验证文件。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 子目录索引与当前进度

| 子目录 | 入口文件 | 作用与当前状态 |
| :--- | :--- | :--- |
| [`./minimal/`](./minimal/) | [`./minimal/AGENTS.md`](./minimal/AGENTS.md) | **极简验证与四文件新工作流样板集**：包含 6 个极简 `.v` 模块，已完成 **`MinVecMaxMerge`（`MinVecMaxMerge_Ports` / `_Rtl` / `_Spec` / `_Proof`）** 在新工作流下的完整重写与纯内核 `C3` 验证（其余 5 个 `.v` 待按新模板重跑）。 |
| [`./real/`](./real/) | [`./real/AGENTS.md`](./real/AGENTS.md) | **真实开源流片级 RTL 四文件验证集（Lake 目标 `RealPorts` / `RealRtl` / `RealSpec` / `RealProof`）**：涵盖源自 `serv`、`verilog-axis`、`verilog-uart` 的全部 10 个真实可综合模块（共 40 个 `.lean` 文件），已 100% 按新四文件并行工作流完成独立规格与零 `sorry` 证明。 |
| [`./syntax_tests/`](./syntax_tests/) | [`./syntax_tests/AGENTS.md`](./syntax_tests/AGENTS.md) | **全语法覆盖压力测试集**：`rtl/` 保留 `st01..st06` 极端可综合语法与 `ns01..ns03` 系统调用/不可综合/黑箱 IP 测试 `.v`；旧版 `.lean` 已清空，四目录骨架已就绪，待按新工作流重跑。 |
| [`./fatal_case/`](./fatal_case/) | [`./fatal_case/AGENTS.md`](./fatal_case/AGENTS.md) | **负面缺陷拦截与证伪演示集（Lake 目标 `Fatal{Ports,Rtl,Spec,Disproof}` + 现场报错目标 `FatalProof`）**：故意将 1 拍延迟加法器 SPEC 对应的 RTL 错写为减法，实测验证“前三步独立通过 $\to$ 第四步证明被内核拦截并自动抓出反例 $\to$ 形式化证伪 `rtl_violates_spec`”的完整防漏检链路。 |
