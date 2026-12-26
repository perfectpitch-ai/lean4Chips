# `./cases/minimal/` — 极简验证集与四文件并行工作流首发样板

本目录对 [`../../basic/Verilog05/`](../../basic/Verilog05/AGENTS.md) 语义底座与 [`../../theorems/`](../../theorems/AGENTS.md) 公共定理库进行验证，并承载新四文件工作流（`_Ports` / `_Rtl` / `_Spec` / `_Proof`）的完整标准样板：**`MinVecMaxMerge`**（组合向量归并）、**`MinSeqCounter`**（时序饱和计数器）以及 **`MinClampUnit` + `MinNestClampAcc`**（两级模块嵌套与黑盒契约分层证明，后两者均由无上下文子智能体按 [`../../spgen/skill.md`](../../spgen/skill.md) 黑盒生成规格与证明）。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 1. 标准子目录索引

| 子目录 | 入口文件 | 说明 |
| :--- | :--- | :--- |
| [`./rtl/`](./rtl/) | [`./rtl/AGENTS.md`](./rtl/AGENTS.md) | 7 个独立可综合的极简 Verilog-2005 模块源码与统一自检测试台 [`./rtl/tb_verify_all.v`](./rtl/tb_verify_all.v)。 |
| [`./tb/`](./tb/) | [`./tb/AGENTS.md`](./tb/AGENTS.md) | 独立非可综合 Verilog-2005 Testbench 与外部 `.hex` 激励镜像（已落盘 [`tb_min_vec_max_merge.v`](./tb/tb_min_vec_max_merge.v) 与 [`min_vec_max_merge_vecs.hex`](./tb/min_vec_max_merge_vecs.hex)）。 |
| [`./lean_ports/`](./lean_ports/) | [`./lean_ports/AGENTS.md`](./lean_ports/AGENTS.md) | Lake 目标 `MinimalPorts`：存放 `<Mod>_Ports.lean` 共享参数与端口契约（已落盘 [`MinVecMaxMerge_Ports.lean`](./lean_ports/MinVecMaxMerge_Ports.lean)、[`MinSeqCounter_Ports.lean`](./lean_ports/MinSeqCounter_Ports.lean)、[`MinClampUnit_Ports.lean`](./lean_ports/MinClampUnit_Ports.lean)、[`MinNestClampAcc_Ports.lean`](./lean_ports/MinNestClampAcc_Ports.lean)）。 |
| [`./lean_rtl/`](./lean_rtl/) | [`./lean_rtl/AGENTS.md`](./lean_rtl/AGENTS.md) | Lake 目标 `MinimalRtl`：存放 `<Mod>_Rtl.lean` 纯硬件实现（已落盘 [`MinVecMaxMerge_Rtl.lean`](./lean_rtl/MinVecMaxMerge_Rtl.lean)、[`MinSeqCounter_Rtl.lean`](./lean_rtl/MinSeqCounter_Rtl.lean)、[`MinClampUnit_Rtl.lean`](./lean_rtl/MinClampUnit_Rtl.lean)、[`MinNestClampAcc_Rtl.lean`](./lean_rtl/MinNestClampAcc_Rtl.lean)）。 |
| [`./lean_spec/`](./lean_spec/) | [`./lean_spec/AGENTS.md`](./lean_spec/AGENTS.md) | Lake 目标 `MinimalSpec`：存放 `<Mod>_Spec.lean` 纯规格定义（已落盘 [`MinVecMaxMerge_Spec.lean`](./lean_spec/MinVecMaxMerge_Spec.lean)、[`MinSeqCounter_Spec.lean`](./lean_spec/MinSeqCounter_Spec.lean)、[`MinClampUnit_Spec.lean`](./lean_spec/MinClampUnit_Spec.lean)、[`MinNestClampAcc_Spec.lean`](./lean_spec/MinNestClampAcc_Spec.lean)）。 |
| [`./lean_proof/`](./lean_proof/) | [`./lean_proof/AGENTS.md`](./lean_proof/AGENTS.md) | Lake 目标 `MinimalProof`：存放 `<Mod>_Proof.lean` 锁定签名与等价证明（已落盘 [`MinVecMaxMerge_Proof.lean`](./lean_proof/MinVecMaxMerge_Proof.lean)、[`MinSeqCounter_Proof.lean`](./lean_proof/MinSeqCounter_Proof.lean)、[`MinClampUnit_Proof.lean`](./lean_proof/MinClampUnit_Proof.lean)、[`MinNestClampAcc_Proof.lean`](./lean_proof/MinNestClampAcc_Proof.lean)）。 |
| [`./lean_tb/`](./lean_tb/) | [`./lean_tb/AGENTS.md`](./lean_tb/AGENTS.md) | Lake 目标 `MinimalTb`：存放不可综合 Testbench 的 Lean 翻译与有限向量形式化验证定理（已落盘 [`TbMinVecMaxMerge_Tb.lean`](./lean_tb/TbMinVecMaxMerge_Tb.lean)）。 |

---

## 2. 一键核验命令

```bash
# 1. 并行编译 Ports / Rtl / Spec / Proof / Tb 与公共定理库 Theorems
lake build

# 2. 运行 iverilog 黄金仿真输出比对（统一模块测试台 + 独立 Testbench）
~/.local/bin/iverilog -g2005 -Wall -o /tmp/tb_min.vvp ./cases/minimal/rtl/*.v \
  && ~/.local/bin/vvp -N /tmp/tb_min.vvp && rm -f /tmp/tb_min.vvp

~/.local/bin/iverilog -g2005 -Wall -o /tmp/tb_vmax.vvp \
  ./cases/minimal/rtl/min_vec_max_merge.v ./cases/minimal/tb/tb_min_vec_max_merge.v \
  && ~/.local/bin/vvp -N /tmp/tb_vmax.vvp && rm -f /tmp/tb_vmax.vvp /tmp/tb_min_vec_max_merge.vcd
```
