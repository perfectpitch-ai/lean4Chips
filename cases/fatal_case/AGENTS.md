# `./cases/fatal_case/` — 负面缺陷拦截与反例证伪测试集（SPEC vs RTL 故意不一致）

本目录专门用于验证新四文件工作流在 **RTL 存在真实功能缺陷（与 SPEC 对不上）** 时的通路行为、SAT 反例自动捕获能力与内核级证伪闭环。遵循全仓统一的 `rtl / lean_ports / lean_rtl / lean_spec / lean_proof` 五目录结构。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 1. 负面测例设计（`FatalVecAdd`：1 周期延迟加法 SPEC vs 故意误写为减法的 RTL）

| 阶段文件 | 编译状态 | 通路行为说明 |
| :--- | :---: | :--- |
| [`./rtl/fatal_vec_add.v`](./rtl/fatal_vec_add.v) | `iverilog` 通过 | 语法完全合法的 1 拍延迟时序模块，但把加法 `a + b` **故意错写成了减法 `a - b`**。 |
| [`./lean_ports/FatalVecAdd_Ports.lean`](./lean_ports/FatalVecAdd_Ports.lean) | `lake build` **通过** | 正常提取 `Params (W := 8)`、`InputPorts (rst, a, b)`、`OutputPorts (y)`。 |
| [`./lean_rtl/FatalVecAdd_Rtl.lean`](./lean_rtl/FatalVecAdd_Rtl.lean) | `lake build` **通过** | 忠实把错误 RTL 翻译为 `a - b`（尚未与 SPEC 比对前，合法减法电路本身无类型错误）。 |
| [`./lean_spec/FatalVecAdd_Spec.lean`](./lean_spec/FatalVecAdd_Spec.lean) | `lake build` **通过** | 对 RTL 盲写，忠实表达真实意图 `y(t+1) = a(t) + b(t)`，与 `_Rtl` 独立并行编译。 |
| [`./lean_proof/FatalVecAdd_Proof.lean`](./lean_proof/FatalVecAdd_Proof.lean) | **`lake build FatalProof` 报错拦截！** | 汇合比对阶段：`env_realizable` 正常通过，但 **`satisfies_spec` 被 Lean 4 内核与 `v05_decide` 当场拦截**，并直接爆出使 `av - bv ≠ av + bv` 的具体反例输入（如 `bv = 255#8, av = 0#8`）！ |
| [`./lean_proof/FatalVecAdd_Disproof.lean`](./lean_proof/FatalVecAdd_Disproof.lean) | `lake build` **通过** | 在锁死 `_Spec` 与 `_Rtl` 禁止篡改的前提下，利用反例在内核中形式化证出 **`theorem rtl_violates_spec : ¬ (... → spec ... (rtl ...))`**，形成数学级 Bug 实锤报告。 |

---

## 2. 现场复现命令

```bash
# 1. 常规构建（验证 Ports / Rtl / Spec 及形式化证伪报告 FatalDisproof 100% 通过）
lake build

# 2. 现场触发负面拦截（直观查看 Lean 编译器阻断错误与自动求解器给出的反例向量）
lake build FatalProof
```
