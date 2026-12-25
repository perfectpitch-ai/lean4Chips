# 四文件并行解耦验证工作流标准规范（`_Ports` / `_Rtl` / `_Spec` / `_Proof` + `./theorems/`）

样板实现：[`../../cases/minimal/lean_ports/MinVecMaxMerge_Ports.lean`](../../cases/minimal/lean_ports/MinVecMaxMerge_Ports.lean) | [`../../cases/minimal/lean_rtl/MinVecMaxMerge_Rtl.lean`](../../cases/minimal/lean_rtl/MinVecMaxMerge_Rtl.lean) | [`../../cases/minimal/lean_spec/MinVecMaxMerge_Spec.lean`](../../cases/minimal/lean_spec/MinVecMaxMerge_Spec.lean) | [`../../cases/minimal/lean_proof/MinVecMaxMerge_Proof.lean`](../../cases/minimal/lean_proof/MinVecMaxMerge_Proof.lean) | 公共定理库：[`../../theorems/AGENTS.md`](../../theorems/AGENTS.md)

---

## 1. 核心架构设计目标

为支撑大型流片级芯片项目从 0 到 1 的团队并行推进，彻底消除 `RTL → Lean`（编译器自动翻译）与 `SPEC → Lean`（架构师 + LLM 编写规格）之间的串行阻塞、名义类型冲突及证明篡改隐患，每个硬件模块 `<Mod>` 统一拆分为**职责正交、命名锁定的四份文件**：

| 阶段与目录 | 文件命名规范 | 生成/维护主体 | 统一 `namespace <Mod>` 内强制暴露的标准声明 | 依赖与读写权限 |
| :--- | :--- | :--- | :--- | :--- |
| **Step 1**<br>`lean_ports/` | `<Mod>_Ports.lean` | **翻译器 `tranx`** 自动提取模块头部生成 | • `structure Params`<br>• `structure InputPorts (p : Params := {})`<br>• `structure OutputPorts (p : Params := {})` | 仅 `import Verilog05.Prelude`；生成后作为双轨公共契约只读锁定 |
| **Step 2**<br>`lean_rtl/` | `<Mod>_Rtl.lean` | **翻译器 `tranx`** 自动编译模块体生成 | • 局部子 `def`（如函数/子块）<br>• `def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p)` | `import <Mod>_Ports`（嵌套时加 `import <Child>_Rtl`）；**零规格、零定理**；支持随时重翻覆盖 |
| **Step 3**<br>`lean_spec/` | `<Mod>_Spec.lean` | **翻译器生成 Virtual Frame 签名壳** $\to$ **SPEC-LLM 独立填空** | • `def valid_params (p : Params) : Prop`<br>• `def assume_env (p : Params) (inp : InputPorts p) : Prop`<br>• `def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop` | **仅 `import <Mod>_Ports`（严禁读取或导入 `<Mod>_Rtl`）**，防止将 RTL 缺陷抄入规格 |
| **Step 4**<br>`lean_proof/` | `<Mod>_Proof.lean` | **翻译器稳态生成锁定定理签名 + 默认策略试探** $\to$ 未过交 **Prover-LLM 受限填空** | • `theorem env_realizable (p : Params) (hp : valid_params p) : ∃ inp, assume_env p inp`<br>• `theorem satisfies_spec (p : Params) (hp : valid_params p) : ∀ inp, assume_env p inp → spec p inp (rtl p inp)` | `import <Mod>_Rtl` + `import <Mod>_Spec` + `import Theorems_*`（嵌套时加 `import <Child>_Proof`）；**前三份文件与定理签名行强制只读** |

---

## 2. 关键工程铁律

1. **为什么必须统一单点定义 `Ports` 而不能在 `Rtl` 和 `Spec` 各写一遍？**
   - Lean 4 的 `structure` 是**名义类型（Nominal Typing）**，两份文件各自声明的同名 `InputPorts` 在内核中属于互不相容的两个类型；统一集中在 `<Mod>_Ports.lean` 并在外层包裹 `namespace <Mod>`，既保证单模块内统一叫 `Params / InputPorts / OutputPorts`，又能在父模块嵌套多个子模块时以 `ChildA.InputPorts` / `ChildB.InputPorts` 零冲突共存。
2. **参数划分原则**：
   - 模块 `parameter`（含默认值）及决定端口位宽的派生参数写入 `<Mod>_Ports.lean` 的 `Params`；
   - 仅服务于模块内部实现的私有 `localparam`（如内部 FSM 状态编码）留在 `<Mod>_Rtl.lean` 内。
3. **两段式稳态证明机制（Step 4A → Step 4B）**：
   - **Step 4A（翻译器稳态出卷 + 自动试探）**：翻译器按固定签名生成 `env_realizable` 与 `satisfies_spec`，在 `-- [PROOF_START] ... -- [PROOF_END]` 槽位填入默认策略（如 `v05_decide` / `simp`）试跑 `lake build`，简单固定位宽组合模块可零 Token 自动闭合；
   - **Step 4B（Prover-LLM 受限闭卷作答）**：对含符号参数 `N`、跨无限周期 `∀ t` 归纳不变式、宽算术或层次化子模块组合的复杂模块，仅允许 Prover-LLM 编辑 `[PROOF_START .. PROOF_END]` 槽位、补充 `private` 局部引理或向顶层 [`../../theorems/`](../../theorems/AGENTS.md) 提交模块无关通用 `C3` 定理。若发现反例，必须停机上报“RTL vs SPEC 差异报告”，严禁修改 `<Mod>_Spec.lean` 或定理签名。
