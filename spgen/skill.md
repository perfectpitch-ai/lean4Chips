---
name: spgen
description: >-
  PPTV2L 结构化形式化规格（`<Mod>_Spec.lean`）与协同定理证明（`<Mod>_Proof.lean`）生成技能。
  当需要基于 `Verilog05` 框架在严格黑盒边界隔离下为指定模块编写规范化 `lean_spec`、
  补充翻译器稳态生成的 `lean_proof` 证明槽位，或在 RTL 与 SPEC 冲突时抓出反例并证伪时使用。
---

# `spgen` — PPTV2L 结构化 `Spec` 与协同 `Proof` 黑盒生成工作流指南

本技能用于指导无上下文智能体在 **PPTV2L**（`Verilog-2005 → Lean 4.37.0` 流片级硬件形式化验证工程，根目录 `/home/shuchang/PPTV2L`）中，在不越界偷看任何 RTL 源码与其他模块代码的前提下，独立编写目标模块 `<Mod>` 的 `<Mod>_Spec.lean` 并协同补全 `<Mod>_Proof.lean`。

---

## 一、 严格的黑盒访问边界铁律（最高优先级，严禁越界！）

在 PPTV2L 工作流中，翻译器已提前为你生成了 `<Mod>_Ports.lean`、`<Mod>_Rtl.lean` 以及锁死定理签名的 `<Mod>_Proof.lean` 外壳（并已在 `lakefile.toml` 中完成注册）。你作为 **Spec & Proof 协同智能体**，必须严格遵守以下**文件访问白名单与黑名单**：

### 1.1 允许访问的文件白名单（仅限以下文件！）
1. **只读**：本技能手册 `/home/shuchang/PPTV2L/spgen/skill.md`；
2. **只读**：目标模块自身的端口契约 `cases/<suite>/lean_ports/<Mod>_Ports.lean`；
3. **只读**：顶层公共可复用定理库导航 [`../theorems/AGENTS.md`](../theorems/AGENTS.md) 及其登记的 `theorems/Theorems_*.lean`（纯框架公共定理，不含任何业务模块代码）；
4. **读写（你的核心产出 1）**：目标模块自身的规格文件 `cases/<suite>/lean_spec/<Mod>_Spec.lean`（以及同步更新该目录下的 `lean_spec/AGENTS.md`）；
5. **受限编辑（你的核心产出 2）**：目标模块自身的证明文件 `cases/<suite>/lean_proof/<Mod>_Proof.lean`（仅允许补充 `private` 局部引理及修改 `-- [PROOF_START: ...]` 与 `-- [PROOF_END]` 之间的证明脚本，严禁修改定理签名！完成后同步更新该目录下的 `lean_proof/AGENTS.md`）。

### 1.2 绝对禁止触碰的黑名单（禁止用 `read_file`、`grep`、`cat`、`find`、`ls` 等任何工具查看！）
1. **严禁查看同模块的 `lean_rtl/<Mod>_Rtl.lean` 与 `rtl/<mod>.v`！**
   - 你不需要、也不允许查看 RTL 源码！在证明阶段，直接通过运行 `/home/shuchang/.elan/bin/lake build` 查看编译器输出的子目标状态，并使用标准展开策略 `dsimp only [rtl, ...]` + `simp only [assign, always_posedge_succ]` + `v05_decide` 与 `rtl` 交互。
2. **严禁查看任何其他硬件模块的 `.lean` 或 `.v` 代码**（包括同目录或兄弟目录下的其他 `*_Ports.lean`、`*_Rtl.lean`、`*_Spec.lean`、`*_Proof.lean`）！
3. **严禁防作弊违规**：零 `sorry`、零自定义 `axiom`、严禁修改 `<Mod>_Ports.lean` 或在证明受阻时为了迎合错误 RTL 而歪曲设计规格需求。

---

## 二、 `Verilog05` 框架核心底座速查手册

构建工具固定为 **`/home/shuchang/.elan/bin/lake`**（在 `/home/shuchang/PPTV2L` 下执行）。所有 `.lean` 文件的文档注释与关键行内注释**统一使用中文**。

### 2.1 `<Mod>_Ports.lean` 的统一接口结构
每个模块均包裹在 `namespace <Mod>` 中，固定提供：
- `structure Params`：模块参数束（带默认值，如 `WIDTH : parameter := 4`）；
- `structure InputPorts (p : Params := {})`：输入信号束（主采样时钟 `clk` 隐式对应离散周期索引 `t : Nat`，不在端口字段中）；
- `structure OutputPorts (p : Params := {})`：输出信号束（字段为 `wire w` 或 `reg w`，二者底层均为周期流函数 `Nat → VVal .unsigned w`）。

### 2.2 四态数据类型、信号流与模块调用约定（`Verilog05.Prelude`）
- **四态值 `VVal (s : Signedness) (w : Nat)`**（`s` 取 `.unsigned` 或 `.signed`）：
  - 底层为双 `BitVec w` 平面 `FourVec w`：`{ val : BitVec w, xz : BitVec w }`（`xz` 某位为 `0` 代表确定二值 `0/1`，为 `1` 代表 `'x'/'z'`）。
  - **二值无 `X/Z` 判定**：`x.isTwoState : Bool`（当且仅当 `x.vec.xz == 0#w` 时为 `true`）。
  - **提取纯二值 `BitVec w`**：`x.valOf : BitVec w`（即 `x.vec.val`；在 `x.isTwoState = true` 下精确代表无符号/有符号位向量）。
  - **常用字面量与转型**：`(0 : VVal .unsigned w)`、`(1 : VVal .unsigned w)`、`VVal.allOnes w .unsigned`、`VVal.allX w .unsigned`、`VVal.assignTo targetW targetS x`、`VVal.castWidth (h : w₁ = w₂) x`。
- **离散周期信号流 `Signal α := Nat → α`**：
  - `wire w (s := .unsigned)` 与 `reg w (s := .unsigned)` 均通过函数应用 `sig t` 取出第 `t : Nat` 拍的 `VVal s w` 值（如 `inp.clr t`、`out.reg_q t`、`out.reg_q (t + 1)`）。
  - 常量激励流：`Signal.const v`（对所有周期恒返回 `v`）。
- **模块对象 `Module InPorts OutPorts`**：
  - `<Mod>_Rtl` 已定义 `def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p)`；
  - `Module` 注册了 `CoeFun`，因此 **`rtl p inp` 的类型直接就是 `OutputPorts p`**。

### 2.3 `open Verilog05` 下的运算符与原语速查表

| 类别 | `Verilog05` 写法 | 类型与语义说明 |
| :--- | :--- | :--- |
| 算术 / 按位 | `a + b`, `a - b`, `a * b`, `-a`, `a &&& b`, `a \|\|\| b`, `a ^^^ b`, `~~~a` | 同类型 `VVal s w` 运算；算术遇任一 `X/Z` 位整条结果全传染为 `'bx` |
| 位拼接 / 重复 | `a ++ b`, `repBit n bit1` | `a ++ b : VVal .unsigned (w₁ + w₂)`；`repBit n b : VVal .unsigned n` |
| 移位 | `a <<ᵥ sh`, `a >>ᵥ sh`, `a >>>ᵥ sh` | `>>>ᵥ` 在 `a` 为 `.signed` 时算术右移，否则逻辑右移 |
| 四态比较 / 逻辑 | `a ==ᵥ b`, `a !=ᵥ b`, `a ===ᵥ b`, `a !==ᵥ b`, `a <ᵥ b`, `a <=ᵥ b`, `a >ᵥ b`, `a >=ᵥ b`, `!ᵥ a`, `a &&ᵥ b`, `a \|\|ᵥ b` | 统一返回 `VVal .unsigned 1`（例如 `a >=ᵥ b` 返回 `1`-bit 四态真值 `1` 或 `0` 或 `'bx`） |
| 一元归约 | `&ᵥ a`, `~&ᵥ a`, `\|ᵥ a`, `~\|ᵥ a`, `^ᵥ a`, `~^ᵥ a` | 返回 `VVal .unsigned 1` |
| 四态三目选择 | `cond ?ᵥ tVal : fVal`（结构体用 `vif cond tSt fSt`） | 条件确定时选对应分支，条件为 `X/Z` 时保守逐位合并 |
| 位选与切片 | `x⟦k⟧`, `x⟦hi : lo⟧`, `x.bit idx`, `x⟦base +: len⟧`, `VVal.slice start len x` | 均返回 `.unsigned`；索引为 `Nat`（如 `k * W`）时优先写 `VVal.slice (k * W) W x` |
| 时序与组合展开 | `assign`, `always_posedge`, `always_posedge_rst`, `always_posedge_rstn` | `assign` 由 `simp only [assign]` 展开；同步时序下一拍 `t + 1` 由 **`always_posedge_succ`** 展开为当拍 `t` 的状态转移函数 |

---

## 三、 阶段 1：结构化 `<Mod>_Spec.lean` 编写规范

### 3.1 `<Mod>_Spec.lean` 强制文件骨架

在 `cases/<suite>/lean_spec/<Mod>_Spec.lean` 中，**只能 `import <Mod>_Ports`**，并在 `namespace <Mod>` 下精确定义以下 3 个固定名称的 `Prop` 函数：

```lean
/-
  <Mod>_Spec
  [Step 3: 基于 <Mod>_Ports 与设计需求独立盲写的受约束功能规格]
-/
import <Mod>_Ports

open Verilog05

namespace <Mod>

/-- 【标准接口 1：参数合法域】如 `p.WIDTH = 4`（或 `True`）。 -/
def valid_params (p : Params) : Prop :=
  ...

/-- 【标准接口 2：全局输入环境前提】如要求所有输入端口在任意周期 `t` 均为确定二值态 `.isTwoState = true`。 -/
def assume_env (p : Params) (inp : InputPorts p) : Prop :=
  ...

/-- 【标准接口 3：核心功能规格】界定合法输入输出轨迹的关系谓词。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ...

end <Mod>
```

### 3.2 保证证明链顺畅闭合的 **5 条 Spec 结构化约束**

1. **量词顺序锁死律**：
   - 最外层固定量化时间周期 **`∀ (t : Nat)`**（若有多条子性质，既可写成 `∀ (t : Nat), P₁ ∧ P₂ ∧ ...`，也可写成 `(∀ t : Nat, P₁) ∧ (∀ t : Nat, P₂)`）；
   - 若有空间通道下标，一律用 **`(k : Nat), k < p.N → ...`**，**严禁使用 `Fin`**。
2. **算子域收敛律（优先停留在 `VVal` / `BitVec` 域）**：
   - 固定位宽（如 `p.WIDTH = 4` 或 `8`）的加减、比较、标志位关系，**直接在 `VVal` 层或 `.valOf`（`BitVec`）层表达**，不要绕到 `Nat` 取模！
   - 例如在 `VVal` 层直接表达通用组合输出与寄存器转移性质（以下 `flag / reg_q / clr / we / din / thresh` 仅为通用占位示意，实际编写时请严格对照目标 `<Mod>_Ports.lean` 的真实字段名）：
     - 组合输出标志：`out.flag t = ((out.reg_q t) >=ᵥ (inp.thresh t))`
     - 同步清零：`inp.clr t = 1 → out.reg_q (t + 1) = 0`
     - 同步写入：`inp.clr t = 0 → inp.we t = 1 → out.reg_q (t + 1) = inp.din t`
     - 依赖旧态二值比较的条件步进：`(out.reg_q t).isTwoState = true → inp.clr t = 0 → inp.we t = 0 → ((out.reg_q t) <ᵥ (inp.thresh t)) = 1 → out.reg_q (t + 1) = (out.reg_q t) + 1`
3. **ASIC 上电 `'bx` 四态真实性准则（极其关键！）**：
   - 在真实芯片与 `Verilog05` 中，未带声明初值的 `reg` 在第 `0` 拍上电初态为全未知 `'bx`（`HasInitX.initX`）！
   - 因此：
     - **同步清零**（`inp.clr t = 1 → out.reg_q (t + 1) = 0`）与**同步写入**（`inp.clr t = 0 → inp.we t = 1 → out.reg_q (t + 1) = inp.din t`）即使在当拍旧态为 `'bx` 时也无条件成立；
     - 但**依赖寄存器旧态算术/比较结果的条件分支**（如根据旧寄存器值是否 `< thresh` 决定步进 `+ 1` 还是保持/钳位），若当拍寄存器旧值本身是 `'bx`，比较结果也是 `1'bx`！因此这类分支在 `spec` 中**必须加上旧态已处于确定二值态的前提 `(out.reg_q t).isTwoState = true`**（或前置一拍已清零的前提）！
4. **`assume_env` 书写准则**：
   - 若设计运行在干净二值输入激励下，推荐直接在 `assume_env` 中声明全周期各输入引脚均为 `.isTwoState = true`：
     ```lean
     def assume_env (p : Params) (inp : InputPorts p) : Prop :=
       ∀ (t : Nat),
         (inp.clr t).isTwoState = true ∧
         (inp.we t).isTwoState = true ∧ ...
     ```
   - 注意对于 `wire 1` 信号，若前提写了 `inp.clr t = 0` 或 `inp.clr t = 1`，它本身也蕴含了二值态。
5. **阶段 1 必做编译检查**：
   - 写完 `<Mod>_Spec.lean` 后，先执行 `/home/shuchang/.elan/bin/lake build <Suite>Spec`（如 `lake build MinimalSpec`），确保 `_Spec.lean` 0 错误、0 警告通过编译，然后再进入阶段 2！

---

## 四、 阶段 2：补全 `<Mod>_Proof.lean` 证明秘籍（无需查看 `_Rtl` 源码！）

翻译器已预先生成好 `cases/<suite>/lean_proof/<Mod>_Proof.lean`（包含锁定的 `env_realizable` 与 `satisfies_spec` 签名以及默认策略试探）。

### 4.1 工作步骤
1. 先直接运行 `/home/shuchang/.elan/bin/lake build <Suite>Proof`（如 `lake build MinimalProof`）：
   - 若翻译器预置的默认策略已经直接编译成功（0 错误、0 警告），则证明直接完成！
   - 若未直接闭合，编译器报错信息会精确打印出展开 `rtl` 后的**当前待证目标（Goal State）**，据此按下方的标准套路修改 `-- [PROOF_START: ...]` 与 `-- [PROOF_END]` 之间的证明体（**严禁修改定理签名行**）。

### 4.2 无需读 `_Rtl` 即可百发百中的 **4 大标准证明套路**

#### 套路 1：`env_realizable` 通用证法
全 `0` 常量信号 `Signal.const 0` 天然满足所有 `.isTwoState = true` 前提：
```lean
refine ⟨{ field1 := Signal.const 0, field2 := Signal.const 0, ... }, ?_⟩
intro t
simp [assume_env, Signal.const, VVal.isTwoState, FourVec.isTwoState]
```

#### 套路 2（头号必知技巧！）：归一化参数位宽投影 `change wire W at ...`
当 `valid_params p` 限定了具体参数（如 `def valid_params (p : Params) : Prop := p.W = 8`）：
1. 先拆开参数结构体并代入：
   ```lean
   cases p with
   | mk W =>
     dsimp [valid_params] at hp
     subst hp
     intro inp h_env
     rcases inp with ⟨ctrl_a, ctrl_b, bus_x, bus_y⟩
     -- 【关键一步】消去结构体字段投影 `{ }.W`，使 `bv_decide` 识别出字面常数位宽 `8`！
     change wire 1 at ctrl_a ctrl_b
     change wire 8 at bus_x bus_y
   ```
   **切记**：如果不写 `change wire 8 at bus_x bus_y`，后续拆出的 `BitVec` 变量类型会是 `BitVec { }.W` 而非 `BitVec 8`，会导致 `v05_decide` 内部的 `bv_decide` 拒绝位爆破！

#### 套路 3：单拍组合与时序寄存器通用“状态抽象免归纳法”
对于任何同步时序模块（内部由 `always_posedge` 驱动状态寄存器），展开 `dsimp only [rtl, spec]` 与 `simp only [assign, always_posedge_succ]` 后，目标中会出现代表第 `t` 拍任意历史寄存器值的项 `always_posedge _ HasInitX.initX t`：
- **根本不需要对 `t : Nat` 做数学归纳**！
- 直接把第 `t` 拍的寄存器表达式 `generalize` 为一个自由四态变量 `q_t : VVal .unsigned 8`（位宽与实际寄存器一致），连同当拍输入信号一起拆成 `⟨⟨val, xz⟩⟩` 双 `BitVec` 平面，再交给 `v05_decide` 一键位爆破即可同时证毕对**所有 `t : Nat`** 成立！
- 完整标准模板（按目标模块实际端口数与位宽替换占位名即可）：
  ```lean
  dsimp only [assume_env] at h_env
  dsimp only [rtl, spec]
  intro t
  have h_in := h_env t
  simp only [assign, always_posedge_succ]
  -- 将第 t 拍的任意寄存器状态与当拍输入概括为四态符号变量
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 8) = q_t
  revert h_in
  generalize ctrl_a t = ca_v
  generalize bus_x t  = bx_v
  rcases q_t  with ⟨⟨qv, qx⟩⟩
  rcases ca_v with ⟨⟨cav, cax⟩⟩
  rcases bx_v with ⟨⟨bxv, bxx⟩⟩
  intro h_in
  -- 若目标是多个 `∧` 合取且含蕴含前提 `→`，用 `refine ⟨?_, ?_, ...⟩` 拆开各子命题后逐个 `intros; v05_decide`！
  refine ⟨?_, ?_, ...⟩
  · v05_decide
  · intros; v05_decide
  ```
  > **小贴士**：`v05_decide` 最擅长处理**无顶层蕴含箭头 `→` 的等式或合取目标**（前提已经在上下文 Hypothesis 里）！因此当子目标是 `H₁ → H₂ → lhs = rhs` 时，务必先 `intro h1 h2` 把前提移入上下文，再调 `v05_decide`！

#### 套路 4：严禁裸跑无限制 `dsimp`
- 不要写不带列表的裸 `dsimp`（会把 `BitVec` 移位展开为 `.toNat` 破坏 `bv_decide`）；始终写带明确名称的 `dsimp only [rtl, spec, assume_env]`。

#### 套路 5：层次化嵌套父模块的两种免读 RTL 证法（严禁读取子模块任何 `.lean` 文件！）
当翻译器生成的 `<Parent>_Proof.lean` 顶部自动带有 `import <SubMod>_Proof` 时，表明父模块内部通过 `Module.instantiate` 例化了已验证的子模块 `<SubMod>`。**你依然绝对禁止读取 `<SubMod>_Ports.lean`、`_<SubMod>_Rtl.lean`、`<SubMod>_Spec.lean`、`<SubMod>_Proof.lean` 或 `<Parent>_Rtl.lean`！** 直接利用统一契约规范与编译器目标反馈闭合证明：
1. **方法 A（黑盒契约定理组合复用 `SubMod.satisfies_spec` — 优先推荐，契合大芯片分层验证）**：
   - 由于全工程所有模块均遵守统一四文件签名规范，子模块必有已证定理：
     `SubMod.satisfies_spec : ∀ p, SubMod.valid_params p → ∀ inp, SubMod.assume_env p inp → SubMod.spec p inp (SubMod.rtl p inp)`；
   - 在父模块证明中先运行 `dsimp only [rtl, spec]` 与 `simp only [Module.instantiate, assign, always_posedge_succ]`（**不展开 `SubMod.rtl`**），从 `lake build` 打印的待证目标中即可直接看到形如 `SubMod.rtl p_sub sub_in` 的子模块实例调用项；
   - 对每个子模块调用项实例化子模块定理并抽象其输出（以下 `SubMod / sub_in / sub_out` 均为通用占位示意）：
     ```lean
     have h_sub := SubMod.satisfies_spec p_sub (by simp [SubMod.valid_params]) sub_in
       (by intro s; have hs := h_env s; simp [SubMod.assume_env, portWire, assign] at hs ⊢; tauto)
     dsimp only [SubMod.spec] at h_sub
     have h_sub_t := h_sub t
     clear h_sub
     -- 将子模块调用整体概括为抽象输出束 sub_out（彻底屏蔽子模块内部 RTL 实现细节！）
     revert h_sub_t
     generalize (SubMod.rtl p_sub sub_in) = sub_out
     intro h_sub_t
     ```
   - 随后将第 `t` 拍的 `sub_out` 各输出字段（如 `sub_out.y t`）连同父模块寄存器与当拍输入一起 `generalize` 并 `rcases` 为双 `BitVec` 平面 `⟨⟨v, x⟩⟩`，`v05_decide` 即可仅凭子模块规格定理 `h_sub_t` 一键证毕父模块性质！
2. **方法 B（内核级联立归约备选 — 适用于小型固定位宽纯组合子模块）**：
   - 若子模块为小型固定位宽组合模块，也可在不读取任何文件的前提下直接在展开列表中加入 `<SubMod>.rtl`（即 `dsimp only [rtl, <SubMod>.rtl, spec]` + `simp only [Module.instantiate, portWire, assign, always_posedge_succ]`），由 Lean 内核直接归约后交 `v05_decide` 闭合。

---

## 五、 负面冲突处置（若发现 RTL 与 SPEC 存在真 Bug）

若按上述套路把所有前提引入上下文、完成 `BitVec` 拆解后，`v05_decide` 仍无法闭合某个分支：
1. 在该分支末尾临时写 `try v05_decide; bv_decide` 运行 `lake build`，查看编译器是否爆出具体反例赋值（`The prover found a counterexample...`）；
2. 仔细核对是你写的 `spec` 漏了合理前提（如忘了要求未复位寄存器旧态 `.isTwoState = true`，若是自身 `spec` 漏写物理前提可修正 `spec`），还是 `rtl` 确实违反了用户给定的设计需求；
3. 若确认是 `rtl` 存在真实逻辑错误，严禁篡改需求，立即上报具体反例输入与冲突细节。

---

## 六、 交付验收清单

1. 未读取任何禁止访问的文件（未读 `*_Rtl.lean`、未读 `*.v`、未读任何其他模块的 `.lean` 代码）；
2. `<Mod>_Spec.lean` 未 `import <Mod>_Rtl`，且完整定义 `valid_params / assume_env / spec`；
3. `<Mod>_Proof.lean` 的 `env_realizable` 与 `satisfies_spec` 签名行未做任何改动，无 `sorry`、无自定义 `axiom`；
4. 在 `/home/shuchang/PPTV2L` 下执行 `/home/shuchang/.elan/bin/lake build` 全量编译返回退出码 `0`（0 错误、0 警告）；
5. 已将新增的 `<Mod>_Spec.lean` 与 `<Mod>_Proof.lean` 简要登记到所在目录的 `lean_spec/AGENTS.md` 与 `lean_proof/AGENTS.md` 中。
