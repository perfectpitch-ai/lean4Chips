/-
  Verilog05.Module
  第 4 阶段（Module Layer）：模块级顶层抽象、层次化子模块例化嵌套与端口位宽适配器。

  架构分层定位（自顶向下调用链 `Module → Logic → Signal → Basic`）：
  1. **`Module InPorts OutPorts`（推荐的顶层标准模块抽象）**：
     - 直接对应 Verilog `module ... endmodule`；
     - `InPorts` 与 `OutPorts` 是由第 2 层原名信号类型（`wire`、`uwire`、`tri`、`reg`）组成的命名端口束结构体；
     - 模块体内部**自顶向下调用第 3 层 `Logic` 原语**（`assign`、`always_star`/`always_comb`、`always_posedge`、
       `always_posedge_rst`/`always_posedge_rstn`、`triBus`）与**第 2 层 `Signal` 原语**构造内部线网和寄存器，
       并通过 `Module.instantiate` + `portWire` 支持任意层级子模块嵌套例化！
  2. **`VModule I S O`（单拍显式状态转移参考描述子）**：
     - 显式暴露状态空间 `S` 与单拍求值核 `eval : S → I → S × O`，供 `GoldenCases` 行为参考基准及显式状态空间归纳使用。
-/
import Verilog05.Tactic

namespace Verilog05

/-! ### 1. 自顶向下连接 `Logic` 与 `Signal` 层的标准 `Module` 抽象 -/

/-- Verilog 标准模块顶层抽象（对应 `module <name> (...) ... endmodule`）：
    - `InPorts`：输入端口信号束（字段为 `wire w s` 等信号类型，采样主时钟 `clk` 隐式对应离散周期 `t : Nat`）；
    - `OutPorts`：输出端口信号束（字段为 `wire w s` 或 `reg w s`，与 Verilog `output wire` / `output reg` 一一对应）；
    - `inst`：模块逻辑体，将输入信号束映射为输出信号束（“模块即大的逻辑信号映射”）。 -/
structure Module (InPorts OutPorts : Type) where
  mk ::
  inst : InPorts → OutPorts

/-- 允许直接将 `m : Module InPorts OutPorts` 当作信号束映射函数 `m inp` 调用。 -/
instance {InPorts OutPorts : Type} : CoeFun (Module InPorts OutPorts) (fun _ => InPorts → OutPorts) where
  coe := Module.inst

namespace Module

/-- 层次化子模块例化原语（对应 Verilog `<ModName> #(...) <instName> (.port(sig), ...);`）：
    保留原 RTL 中的实例名 `_instName` 以便代码审查与层次溯源，编译与证明期零开销直接展开为 `m.inst ports`。 -/
@[simp] def instantiate {InPorts OutPorts : Type}
    (_instName : String) (m : Module InPorts OutPorts) (ports : InPorts) : OutPorts :=
  m.inst ports

/-- 两个 `Module` 的管道串联组合（前级输出端口束直接接入后级输入端口束）。 -/
@[simp] def comp {A B C : Type} (m₁ : Module A B) (m₂ : Module B C) : Module A C :=
  Module.mk fun a => m₂.inst (m₁.inst a)

end Module

/-- IEEE 1364-2005 第 12.3.3 节**信号级**子模块端口连接适配器（对应 `.formal_port(actual_sig)`）：
    标准规定端口连接在语义上严格等价于一条隐式连续赋值 `assign`（扩展方式仅取决于右端信号自身的符号性 `sr`）。
    本函数直接自顶向下调用第 3 层 `assign`，将实参信号适配为目标端口 `wire targetW targetS`。 -/
@[simp] def portWire {sr : Signedness} {wr : Nat}
    (targetW : Nat) (targetS : Signedness := .unsigned)
    (actual : Signal (VVal sr wr)) : wire targetW targetS :=
  assign actual targetW targetS

/-! ### 2. 单拍状态机参考描述子 `VModule`（供 `GoldenCases` 参照模型与显式状态归纳使用） -/

/-- Verilog 单拍状态转移描述结构：
    - `I`：输入端口束结构体（采样主时钟 `clk` 隐式对应周期推进，不放入普通组合数据端口）；
    - `S`：内部跨周期状态寄存器结构体（可聚合本模块 `reg` 与所有被例化子模块的 `State`）；
    - `O`：输出端口束结构体；
    - `init`：第 `0` 拍上电初始状态（ASIC 默认由 `HasInitX` 给出全 `'bx`）；
    - `eval`：单拍求值函数，给定当拍寄存器旧态 `s` 与当拍输入 `inp`，返回 `(下一拍新状态 s', 当拍组合输出 out)`。 -/
structure VModule (I S O : Type) where
  init : S
  eval : S → I → S × O

namespace VModule

/-- 构造纯组合模块（无内部跨周期寄存器，`State = Unit`，严格零周期延迟）。 -/
@[simp] def mkComb {I O : Type} (combFn : I → O) : VModule I Unit O :=
  { init := ()
    eval := fun _ inp => ((), combFn inp) }

/-- 构造标准同步时序模块（自动使用 `HasInitX.initX` 全 `'bx` 作为第 `0` 拍上电初态）。 -/
@[simp] def mkSeq {I S O : Type} [HasInitX S] (evalFn : S → I → S × O) : VModule I S O :=
  { init := HasInitX.initX
    eval := evalFn }

/-- 单拍下一状态投影函数 `step s inp := (eval s inp).1`。 -/
@[simp] def step {I S O : Type} (m : VModule I S O) (s : S) (inp : I) : S :=
  (m.eval s inp).1

/-- 单拍当拍输出投影函数 `out s inp := (eval s inp).2`。 -/
@[simp] def out {I S O : Type} (m : VModule I S O) (s : S) (inp : I) : O :=
  (m.eval s inp).2

/-- 投射出模块在给定输入信号流 `inp : Signal I` 下的完整寄存器状态轨迹 `Signal S`：
    - 第 `0` 拍为 `m.init`；
    - 第 `t + 1` 拍为 `m.step (stateStream t) (inp t)`。 -/
def stateStream {I S O : Type} (m : VModule I S O) (inp : Signal I) : Signal S
  | 0     => m.init
  | t + 1 => m.step (m.stateStream inp t) (inp t)

@[simp] theorem stateStream_zero {I S O : Type} (m : VModule I S O) (inp : Signal I) :
    m.stateStream inp 0 = m.init := rfl

@[simp] theorem stateStream_succ {I S O : Type} (m : VModule I S O) (inp : Signal I) (t : Nat) :
    m.stateStream inp (t + 1) = m.step (m.stateStream inp t) (inp t) := rfl

/-- 将模块整体提升为“信号到信号的映射函数” `Signal I → Signal O`（Phase 4 核心语义接口）。 -/
@[simp] def run {I S O : Type} (m : VModule I S O) (inp : Signal I) : Signal O :=
  fun t => m.out (m.stateStream inp t) (inp t)

/-- 纯组合模块不改周期定理：`mkComb f` 在第 `t` 拍的输出恒等于 `f (inp t)`。 -/
@[simp] theorem mkComb_run {I O : Type} (f : I → O) (inp : Signal I) (t : Nat) :
    (mkComb f).run inp t = f (inp t) := rfl

/-- 模块串联组合（`m₁` 的输出直接接入 `m₂` 的输入，状态空间自动聚合为 `S₁ × S₂`）。 -/
@[simp] def compose {I M O S₁ S₂ : Type}
    (m₁ : VModule I S₁ M) (m₂ : VModule M S₂ O) : VModule I (S₁ × S₂) O :=
  { init := (m₁.init, m₂.init)
    eval := fun (s₁, s₂) inp =>
      let (s₁', mid) := m₁.eval s₁ inp
      let (s₂', out) := m₂.eval s₂ mid
      ((s₁', s₂'), out) }

/-- Moore 输出解耦子模块结构：当某子模块的输出 `mooreOut : S → O_moore` 仅依赖其自身寄存器状态而不依赖当拍输入时，
    父模块可先读取 `sub.mooreOut s.sub`，计算互连反馈组合信号后再调用 `sub.eval s.sub subIn`，彻底消除假性模块级组合环！ -/
structure MooreModule (I S O_moore O_mealy : Type) where
  init     : S
  mooreOut : S → O_moore
  eval     : S → I → S × O_mealy

/-- 有限周期可执行仿真器：给定逐拍输入列表 `inputs`，从指定初态（默认 `m.init`）出发依次执行并返回每拍的 `(当拍旧态, 当拍输出, 下一拍新态)` 轨迹。 -/
def simulate {I S O : Type} (m : VModule I S O) (inputs : List I) (s₀ : S := m.init) :
    List (S × O × S) :=
  match inputs with
  | [] => []
  | inp :: rest =>
    let (s', o) := m.eval s₀ inp
    (s₀, o, s') :: m.simulate rest s'

/-- 模块级无限周期归纳不变式与安全性质验证定理：
    只需证明起始拍 `t₀` 满足状态不变式 `Inv`，且每拍转移保持 `Inv` 并蕴含输出性质 `Post`，
    即可得出对整条无限时钟轨迹 `∀ t ≥ t₀` 状态不变式与输出性质同时恒成立！ -/
theorem invariant {I S O : Type}
    (m : VModule I S O)
    (inp : Signal I)
    (Inv : S → Prop)
    (Post : S → I → O → Prop)
    (t₀ : Nat := 0)
    (h_base : Inv (m.stateStream inp t₀))
    (h_step : ∀ t, t ≥ t₀ → Inv (m.stateStream inp t) →
      Inv (m.step (m.stateStream inp t) (inp t)) ∧
      Post (m.stateStream inp t) (inp t) (m.out (m.stateStream inp t) (inp t))) :
    ∀ t, t ≥ t₀ →
      Inv (m.stateStream inp t) ∧
      Post (m.stateStream inp t) (inp t) (m.run inp t) := by
  -- 第一阶段：先通过自然数数学归纳法证明状态不变式 `Inv` 在所有周期 `t ≥ t₀` 上恒成立
  have h_inv_all : ∀ t, t ≥ t₀ → Inv (m.stateStream inp t) := by
    intro t ht
    induction t with
    | zero =>
      -- `0 ≥ t₀` 推出 `t₀ = 0`，直接由初始基例 `h_base` 给出
      have h0 : t₀ = 0 := Nat.eq_zero_of_le_zero ht
      subst h0
      exact h_base
    | succ k ih =>
      -- 若 `t₀ ≤ k`，则由前驱拍 `k` 的归纳假设 `ih hle` 及单步状态保持 `(h_step k ...).1` 递推至 `k + 1`；
      -- 否则 `t₀ = k + 1` 恰为基例起始拍，同样由 `h_base` 给出
      by_cases hle : t₀ ≤ k
      · rw [stateStream_succ]
        exact (h_step k hle (ih hle)).1
      · have heq : t₀ = k + 1 := by omega
        subst heq
        exact h_base
  -- 第二阶段：对任意 `t ≥ t₀`，先取出已证的状态不变式 `hi : Inv (stateStream t)`，
  -- 再代入 `(h_step t ht hi).2` 即可直接得到当拍模块运行输出 `m.run inp t` 满足性质 `Post`！
  intro t ht
  have hi := h_inv_all t ht
  exact ⟨hi, (h_step t ht hi).2⟩

end VModule

/-- IEEE 1364-2005 第 12.3.3 节子模块例化端口连接适配器（`.port(actual)`）：
    输入端口连接等价于隐式连续赋值 `port_formal = actual_expr`；
    输出端口连接等价于隐式连续赋值 `actual_lhs = port_formal`（严格按右端自身符号属性扩展/截断至左端位宽！）。 -/
@[simp] def portConn {sr : Signedness} {wr : Nat}
    (targetW : Nat) (targetS : Signedness := .unsigned) (actual : VVal sr wr) :
    VVal targetS targetW :=
  VVal.assignTo targetW targetS actual

end Verilog05
