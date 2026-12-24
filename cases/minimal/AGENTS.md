# `./cases/minimal/` — `Verilog05` 极简验证与 `Lean-RTL / Lean-SPEC` 范式打样集

本子目录用于对 [`../../basic/Verilog05/`](../../basic/Verilog05/AGENTS.md) 语义底座进行端到端可运行性核验，并作为 **`Lean-RTL`（纯 `def` 硬件实现）与 `Lean-SPEC`（`Inputs → Outputs → Prop` 规格 + 辅助子定理 + 紧随其后的总验证 `theorem`）分离架构**的首发试点目录。本目录下严格只设 `rtl/`、`lean_rtl/`、`lean_spec/` 三个子目录。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 1. 三大子目录构成

| 子目录 | 入口文件 | 说明 |
| :--- | :--- | :--- |
| [`./rtl/`](./rtl/) | [`./rtl/AGENTS.md`](./rtl/AGENTS.md) | 6 个独立可综合的极简 Verilog-2005 模块源码与统一自检测试台 [`./rtl/tb_verify_all.v`](./rtl/tb_verify_all.v)。 |
| [`./lean_rtl/`](./lean_rtl/) | [`./lean_rtl/AGENTS.md`](./lean_rtl/AGENTS.md) | Lake 构建目标 `MinimalCases` 的源码根目录，直接平铺 6 个与 `rtl/` 对应的 `.lean` 硬件模型（其中 `MinVecMaxMerge.lean` 严格遵循纯 `def`/子 `def` 零定理分离规范）。 |
| [`./lean_spec/`](./lean_spec/) | [`./lean_spec/AGENTS.md`](./lean_spec/AGENTS.md) | Lake 构建目标 `MinimalSpec` 的源码根目录，直接存放辅助可复用小定理、`Lean-SPEC` 规格 `def` 以及紧接在该 `def` 之后的最终正确性验证 `theorem`（[`./lean_spec/MinVecMaxMergeSpec.lean`](./lean_spec/MinVecMaxMergeSpec.lean)）。 |

---

## 2. 六组对照模块与双向核验结果对照表

| 类别 | Verilog RTL | `Lean-RTL` 模块 | `Lean-SPEC` 与定理位置 | 核验状态（`iverilog` 对拍 + 定理证明） |
| :--- | :--- | :--- | :--- | :--- |
| 纯组合 1 | [`./rtl/min_comb_alu.v`](./rtl/min_comb_alu.v) | [`./lean_rtl/MinCombAlu.lean`](./lean_rtl/MinCombAlu.lean) | 内嵌早期自检定理 | 5 拍波形 100% 一致；已证加减互逆与负号算术右移保持定理 |
| 纯组合 2 | [`./rtl/min_comb_loop_gen.v`](./rtl/min_comb_loop_gen.v) | [`./lean_rtl/MinCombLoopGen.lean`](./lean_rtl/MinCombLoopGen.lean) | 内嵌早期自检定理 | 5 拍波形 100% 一致；已证四态位反转对合性与计数上界/非零等价定理 |
| 同步时序 1 | [`./rtl/min_seq_counter.v`](./rtl/min_seq_counter.v) | [`./lean_rtl/MinSeqCounter.lean`](./lean_rtl/MinSeqCounter.lean) | 内嵌早期自检定理 | 8 拍波形（含第 0 拍 `4'bxxxx`）100% 一致；已证无限周期 `∀ t ≥ 1` 消 `'bx` 且不超限 |
| 异步复位时序 2 | [`./rtl/min_seq_async_acc.v`](./rtl/min_seq_async_acc.v) | [`./lean_rtl/MinSeqAsyncAcc.lean`](./lean_rtl/MinSeqAsyncAcc.lean) | 内嵌早期自检定理 | 8 拍波形 100% 一致；已证任意周期 `rst_n t = 0` 当拍立即清零 |
| 层次模块嵌套 3 | [`./rtl/min_hier_mac.v`](./rtl/min_hier_mac.v) | [`./lean_rtl/MinHierMac.lean`](./lean_rtl/MinHierMac.lean) | 内嵌早期自检定理 | 6 拍波形 100% 一致；已由 `v05_decide` 一键证明跨层次缩放累加精确算术定理 |
| **新范式打样 4**<br>*(参数化向量最大值合并)* | [`./rtl/min_vec_max_merge.v`](./rtl/min_vec_max_merge.v) | [`./lean_rtl/MinVecMaxMerge.lean`](./lean_rtl/MinVecMaxMerge.lean)<br>*(纯 `def` + 子 `def` `elem_max`)* | [`./lean_spec/MinVecMaxMergeSpec.lean`](./lean_spec/MinVecMaxMergeSpec.lean)<br>*(辅助小定理 + `def spec` + 紧接总 `theorem`)* | 3 拍波形（`20503080` / `ffff8002` / `12345678`）100% 一致；**纯内核 `C3` 级证明对任意向量长度 `N` 与任意元素位宽 `ELEM_W` 均满足 `min_vec_max_merge_spec`！** |

---

## 3. 一键复现双向对拍命令

```bash
# 1. 运行 Lean 4 编译（MinimalCases + MinimalSpec）与全部形式化定理核验
lake build MinimalCases MinimalSpec

# 2. 运行 iverilog 黄金仿真输出比对
~/.local/bin/iverilog -g2005 -Wall -o /tmp/tb_min.vvp ./cases/minimal/rtl/*.v \
  && ~/.local/bin/vvp -N /tmp/tb_min.vvp && rm -f /tmp/tb_min.vvp
```
