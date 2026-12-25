# `./cases/fatal_case/lean_proof/` — 负面测例阻断现场与形式化证伪报告

上级入口：[`../AGENTS.md`](../AGENTS.md)

- [`./FatalVecAdd_Proof.lean`](./FatalVecAdd_Proof.lean)（按需运行目标 `FatalProof`）：演示 `satisfies_spec` 遭遇 RTL 与 SPEC 冲突时被编译器拦截并输出具体反例赋值（`bv = 255#8` 等）的真实报错现场；
- [`./FatalVecAdd_Disproof.lean`](./FatalVecAdd_Disproof.lean)（默认回归目标 `FatalDisproof`）：形式化证明 `rtl_violates_spec`（`¬ ∀ inp, assume_env {} inp → spec {} inp (rtl {} inp)`）。
