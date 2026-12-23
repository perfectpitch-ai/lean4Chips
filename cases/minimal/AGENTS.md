# `./cases/minimal/` — `Verilog05` 框架极简组合/时序对照验证集

本子目录用于对 [`../../basic/Verilog05/`](../../basic/Verilog05/AGENTS.md) 已构建完成的**数据层 + 原名信号层（`wire`/`uwire`/`reg`/`integer`/`genvar`）+ 组合逻辑层 + 时序逻辑层**进行端到端可运行性与健全性核验，提供 1:1 对照的极简可综合 Verilog 代码与 Lean 4 代码。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 1. 目录构成

| 路径 | 类型 | 说明 |
| :--- | :---: | :--- |
| [`./verilog/`](./verilog/) | 子目录（见 [`./verilog/AGENTS.md`](./verilog/AGENTS.md)） | 5 个独立可综合的极简 Verilog-2005 模块源码（全部通过 `iverilog -g2005 -Wall` 检查）。 |
| [`./lean/`](./lean/) | 子目录（见 [`./lean/AGENTS.md`](./lean/AGENTS.md)） | Lake 构建目标 `MinimalCases` 的源码根目录，下辖与上述 5 个 `.v` 一一对应的 Lean 4 模型、多拍波形输出与零 `sorry` 形式化定理证明。 |
| [`./tb_verify_all.v`](./tb_verify_all.v) | 仿真测试台 | 使用与 Lean `#eval` 完全一致的激励向量在 `iverilog` 中跑出黄金四态波形表，便于一键对比。 |

---

## 2. 五组对照模块与双向核验结果对照表

| 类别 | Verilog 源码 | Lean 4 对照模块 | 重点验证的原名类型与逻辑构造 | 核验状态（`iverilog` 对拍 + 定理证明） |
| :--- | :--- | :--- | :--- | :--- |
| 纯组合 1 | [`./verilog/min_comb_alu.v`](./verilog/min_comb_alu.v) | [`./lean/MinimalCases/MinCombAlu.lean`](./lean/MinimalCases/MinCombAlu.lean) | `parameter`、有符号 `wire` / `reg`、`always_star` + `vcase`、算术右移 `>>>`、`assign`、算术 `'bx` 传染 | 5 拍波形 100% 一致；已由 `bv_decide` 证明加减互逆与负号算术右移保持定理 |
| 纯组合 2 | [`./verilog/min_comb_loop_gen.v`](./verilog/min_comb_loop_gen.v) | [`./lean/MinimalCases/MinCombLoopGen.lean`](./lean/MinimalCases/MinCombLoopGen.lean) | `uwire`、`clog2`、**`genvar`** (`generateFold`)、**`integer`** (`vfor` 32位循环累加)、**`vcasez`** (`4'b1???`) | 5 拍波形 100% 一致；已由 `bv_decide` 证明四态位反转对合性与计数上界/非零等价定理 |
| 同步时序 1 | [`./verilog/min_seq_counter.v`](./verilog/min_seq_counter.v) | [`./lean/MinimalCases/MinSeqCounter.lean`](./lean/MinimalCases/MinSeqCounter.lean) | **`always_posedge`**（第 0 拍 `'bx` 上电态、同步复位、并行加载、饱和自增反馈环） | 8 拍波形（含第 0 拍 `4'bxxxx`）100% 一致；已用 `always_posedge_invariant` + `bv_decide` 证明**无限周期 `∀ t ≥ 1` 消除 `'bx` 且永不超限** |
| 异步复位时序 2 | [`./verilog/min_seq_async_acc.v`](./verilog/min_seq_async_acc.v) | [`./lean/MinimalCases/MinSeqAsyncAcc.lean`](./lean/MinimalCases/MinSeqAsyncAcc.lean) | **`always_posedge_rstn`**（三 `reg` 并发 NBA 更新、第 0 拍即时异步复位清零与中途复位响应） | 8 拍波形（含第 0 拍与第 5 拍即时清零）100% 一致；已形式化证明任意周期 `rst_n t = 0` 当拍立即清零 |
| 层次模块嵌套 3 | [`./verilog/min_hier_mac.v`](./verilog/min_hier_mac.v) | [`./lean/MinimalCases/MinHierMac.lean`](./lean/MinimalCases/MinHierMac.lean) | **`VModule`** 父子模块嵌套例化、**`portConn`** 端口位宽适配、三目语法糖 `c ?ᵥ t : f`、**`v05_decide`** | 6 拍波形（含第 0 拍 `12'bxxxxxxxxxxxx`）100% 一致；已由 `v05_decide` 一键证明跨层次缩放累加精确算术定理 |

---

## 3. 一键复现双向对拍命令

```bash
# 1. 运行 Lean 4 编译、#eval 波形打印与全部形式化定理核验
lake build

# 2. 运行 iverilog 黄金仿真输出比对
~/.local/bin/iverilog -g2005 -Wall -o /tmp/tb_min.vvp ./cases/minimal/verilog/*.v ./cases/minimal/tb_verify_all.v \
  && ~/.local/bin/vvp /tmp/tb_min.vvp && rm -f /tmp/tb_min.vvp
```
