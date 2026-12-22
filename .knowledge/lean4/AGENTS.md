# `.knowledge/lean4/` — Lean 4 版本化规范查询与硬件验证知识内核

本子目录负责维护 **Lean 4 任意特定版本的官方规范/标准库源码查询方法与经典教材链接**，并提炼在 Lean 4 中构建硬件语义底座与自动化证明所需的核心语言机制、`Init.Data.BitVec` 精确手册与证明 Tactic 体系。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 1. Lean 4 特定版本（`<X.Y.Z>`）规范查询指南与经典教材

Lean 4 每月发布稳定版本，工程内通过 `lean-toolchain` 文件（如 `leanprover/lean4:v4.37.0`）精确锁定版本。智能体在编写底座代码或生成目标 Lean 4 代码时，必须先确认目标版本号 `<X.Y.Z>` 并按以下路径核查：

### 1.1 指定版本语言规范与标准库源码查询
1. **官方语言参考手册（The Lean Language Reference，Verso 构建）**：
   - **指定稳定版 `<X.Y.Z>` 入口**（注意 URL 中版本号**不带 `v`**）：
     `https://lean-lang.org/doc/reference/<X.Y.Z>/`
     *(示例：`https://lean-lang.org/doc/reference/4.37.0/`，其中 `Basic-Types/Bitvectors/` 章节为位向量与 `bv_decide` 权威规范。)*
   - **滚动最新版入口**：https://lean-lang.org/doc/reference/latest/
   - **各版本变更说明（Release Notes，`4.0.0` 至今）**：https://lean-lang.org/doc/reference/latest/releases/
   - **参考手册源码仓库**：https://github.com/leanprover/reference-manual
2. **指定版本标准库（`Init` / `Std`）精确 API 源码真值**（注意 GitHub Tag **带前缀 `v`**）：
   - 指定版本源码根目录：`https://github.com/leanprover/lean4/tree/v<X.Y.Z>/src`
   - 指定版本 `BitVec` 定义与引理：`https://github.com/leanprover/lean4/tree/v<X.Y.Z>/src/Init/Data/BitVec`
   - 指定版本 `bv_decide` 实现：`https://github.com/leanprover/lean4/tree/v<X.Y.Z>/src/Std/Tactic/BVDecide`
   - 指定版本 Release 页面：`https://github.com/leanprover/lean4/releases/tag/v<X.Y.Z>`
3. **在线 API 检索工具**：
   - Lean 官方 Core API 文档：https://lean-lang.org/doc/api/
   - 社区 `Init` / `Std` / `Mathlib4` 综合 API 文档：https://leanprover-community.github.io/mathlib4_docs/
   - Loogle（按类型签名搜索 `BitVec` 函数与定理）：https://loogle.lean-lang.org/

### 1.2 经典教材与学习资源链接
- **Theorem Proving in Lean 4 (TPIL4)**（依赖类型论、命题与证明、归纳类型、Tactic 证明权威教材）：https://leanprover.github.io/theorem_proving_in_lean4/ （官方镜像：https://lean-lang.org/theorem_proving_in_lean4/ ）
- **Functional Programming in Lean (FPIL)**（`structure`、类型类、单子与函数式程序组织经典教材）：https://lean-lang.org/functional_programming_in_lean/
- **Lean 官方文档总导航**：https://lean-lang.org/documentation/
- **Metaprogramming in Lean 4**（宏、自定义 DSL 与 Tactic 元编程教程）：https://leanprover-community.github.io/lean4-metaprogramming-book/

---

## 2. 目录内知识文档索引

1. [`01-language-and-modeling-core.md`](./01-language-and-modeling-core.md) — **版本锁定与硬件建模核心语言机制**
   - `lean-toolchain` 与 Lake 工程管理、`structure` / `inductive` 选型、标识符转义（`«...»`）、依赖位宽参数与 Lean 内核总函数停机约束。
2. [`02-bitvec-reference.md`](./02-bitvec-reference.md) — **`Init.Data.BitVec` 完整精确规范手册（以 `4.37.0` 为基准，核心必读）**
   - `BitVec w` 逻辑模型、字面量语法（`5#8` 与 `5#'lt`）、扩展/切片/异构移位、有符号运算（`sdiv`、`srem` vs `smod`）、除零约定及 `BitVec.cast` 规范用法。
3. [`03-proof-automation.md`](./03-proof-automation.md) — **面向 RTL 形式化验证的 Tactic 自动化武器库**
   - `bv_decide`（SAT Bit-blasting + LRAT 证书原生校验）、`grind`（SMT 多引擎协同推理）与 `simp`/`omega` 的适用边界及面向自动证明的代码生成准则。

## 3. 子目录与维护说明

当前目录下无更深层子目录。当项目升级锁定的 Lean 4 工具链版本或调整核心证明策略导致知识内容变化时，必须同步更新对应文档与本 `AGENTS.md`。
