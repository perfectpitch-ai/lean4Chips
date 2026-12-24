/-
  Verilog05.Logic.Combinational
  第 3 阶段（组合逻辑部分）：实现不改变时钟周期（`t ↦ t`）的 Verilog-2005 组合逻辑构造：
  - 连续赋值 `assign`（自动遵循 IEEE 1364-2005 第 5.5.3 节按 RHS 符号扩展/截断至目标 `wire` 位宽）
  - 组合过程块 `always_star` / `always_comb`（对应 `always @(*)`）
  - 支持任意元组/状态复合合并的四态条件分支 `vif`、`vcase`、`vcasez`、`vcasex`
  - 使用 `integer` 的过程有界静态 `vfor` / `vrepeat` 循环与使用 `genvar` 的 `generateFor` / `generateFold` 生成块组合子
  - 多驱动三态总线 `triBus` 决议
-/
import Verilog05.Signal

namespace Verilog05

/-! ### 1. 支持多变量同步分支合并的 `MuxMergeable` 类型类 -/

/-- 支持在四态未知条件（`cond = 1'bx`）下按硬件 MUX 语义逐位收敛分支的类型类。
    不仅支持单个 `FourVec` / `VVal`，还支持元组 `α × β`，从而可在 `always @(*)` 中一次合并多个被赋值的 `reg` 变量！ -/
class MuxMergeable (α : Type) where
  mux4 : {sc : Signedness} → {wc : Nat} → VVal sc wc → α → α → α
  bmux : Bool → α → α → α

instance {w : Nat} : MuxMergeable (FourVec w) where
  mux4 cond t f := FourVec.mux cond.vec t f
  bmux c t f :=
    { val := bif c then t.val else f.val,
      xz  := bif c then t.xz  else f.xz }

instance {s : Signedness} {w : Nat} : MuxMergeable (VVal s w) where
  mux4 cond t f := VVal.mux cond t f
  bmux c t f := ⟨MuxMergeable.bmux c t.vec f.vec⟩

instance {α β : Type} [MuxMergeable α] [MuxMergeable β] : MuxMergeable (α × β) where
  mux4 cond t f := (MuxMergeable.mux4 cond t.1 f.1, MuxMergeable.mux4 cond t.2 f.2)
  bmux c t f := (MuxMergeable.bmux c t.1 f.1, MuxMergeable.bmux c t.2 f.2)

instance : MuxMergeable Unit where
  mux4 _ _ _ := ()
  bmux _ _ _ := ()

@[simp] theorem MuxMergeable.mux4_vval {sc s : Signedness} {wc w : Nat}
    (cond : VVal sc wc) (t f : VVal s w) :
    MuxMergeable.mux4 cond t f = VVal.mux cond t f := rfl

@[simp] theorem MuxMergeable.mux4_pair {sc : Signedness} {wc : Nat} {α β : Type}
    [MuxMergeable α] [MuxMergeable β]
    (cond : VVal sc wc) (t f : α × β) :
    MuxMergeable.mux4 cond t f = (MuxMergeable.mux4 cond t.1 f.1, MuxMergeable.mux4 cond t.2 f.2) := rfl

@[simp] theorem MuxMergeable.bmux_fourvec {w : Nat} (c : Bool) (t f : FourVec w) :
    MuxMergeable.bmux c t f =
      { val := bif c then t.val else f.val, xz := bif c then t.xz else f.xz } := rfl

@[simp] theorem MuxMergeable.bmux_vval {s : Signedness} {w : Nat} (c : Bool) (t f : VVal s w) :
    MuxMergeable.bmux c t f = ⟨MuxMergeable.bmux c t.vec f.vec⟩ := rfl

@[simp] theorem MuxMergeable.bmux_pair {α β : Type} [MuxMergeable α] [MuxMergeable β]
    (c : Bool) (t f : α × β) :
    MuxMergeable.bmux c t f = (MuxMergeable.bmux c t.1 f.1, MuxMergeable.bmux c t.2 f.2) := rfl

/-! ### 2. 连续赋值 `assign` 与组合过程块 `always @(*)`（严格保持周期不变） -/

/-- Verilog 连续赋值 `assign lhs = rhs;`：
    在每个周期 `t` 同步求值 `rhs t`（零周期延迟），并按 IEEE 1364-2005 第 5.5.3 节扩展/截断为目标 `wire targetW targetS`。 -/
@[simp] def assign {sr : Signedness} {wr : Nat}
    (rhs : Signal (VVal sr wr))
    (targetW : Nat := wr)
    (targetS : Signedness := .unsigned) : wire targetW targetS :=
  fun t => VVal.assignTo targetW targetS (rhs t)

/-- 组合逻辑不改周期定理：`assign` 在第 `t` 拍的输出仅依赖 `rhs` 在同一拍 `t` 的值。 -/
theorem assign_same_cycle {sr : Signedness} {wr : Nat}
    (rhs : Signal (VVal sr wr)) (targetW : Nat) (targetS : Signedness) (t : Nat) :
    (assign rhs targetW targetS) t = VVal.assignTo targetW targetS (rhs t) := rfl

/-- Verilog-2005 组合过程块 `always @(*) begin ... end`：
    在每个时钟周期 `t` 读取当拍输入信号并立即计算出组合输出（不改变周期！）。 -/
@[simp] def always_star {O : Type} (body : Nat → O) : Signal O :=
  fun t => body t

/-- `always_star` 的语义别名（方便未来向 SystemVerilog `always_comb` 平滑过渡）。 -/
@[simp] def always_comb {O : Type} (body : Nat → O) : Signal O :=
  always_star body

/-! ### 3. 过程块内的条件分支（`vif` / `vcase` / `vcasez` / `vcasex`）与静态循环（`vfor` / `vrepeat` / `generateFor` / `generateFold`） -/

/-- 硬件精确四态 `if (cond) thenVal else elseVal`：
    - 当 `cond` 含至少一位确定 `1` 时取 `thenVal`；
    - 当 `cond` 全为确定 `0` 时取 `elseVal`；
    - 当 `cond` 处于 `x`/`z` 不确定态时，对双分支执行硬件 MUX 逐位收敛（避免仿真 X-optimism 掩盖流片隐患！）。 -/
@[simp] def vif {sc : Signedness} {wc : Nat} {α : Type} [MuxMergeable α]
    (cond : VVal sc wc) (thenVal elseVal : α) : α :=
  MuxMergeable.mux4 cond thenVal elseVal

/-- 纯 LRM 第 9.4 节仿真模式 `if`（将 `x`/`z` 条件直接视作假并走 `else` 分支，仅在与传统事件仿真器对比 X-optimism 行为时备用）。 -/
@[simp] def vifSim {sc : Signedness} {wc : Nat} {α : Type}
    (cond : VVal sc wc) (thenVal elseVal : α) : α :=
  let c := cond.redOr.vec
  if c.xz == 0#1 && c.val == 1#1 then thenVal else elseVal

/-- Verilog `case (sel)` 有序优先级多路分支（自上而下首次匹配，支持四态未知选择器安全合并）：
    `branches` 为 `(分支标签, 分支结果)` 列表，`defaultVal` 为 `default:`（若原代码无 `default` 则传入块首初值）。 -/
@[simp] def vcase {ss sp : Signedness} {ws wp : Nat} {α : Type} [MuxMergeable α]
    (sel : VVal ss ws)
    (branches : List (VVal sp wp × α))
    (defaultVal : α) : α :=
  match branches with
  | [] => defaultVal
  | (pat, val) :: rest =>
    vif (VVal.eq sel pat) val (vcase sel rest defaultVal)

/-- Verilog `casez (sel)` 带 `?`/`z` 通配掩码的有序优先级多路分支（使用字段级 `bmux` / `bif`，可直接被 `bv_decide` 一键求解！）。 -/
@[simp] def vcasezGo {sp : Signedness} {cw wp : Nat} {α : Type} [MuxMergeable α]
    (cs : Signedness) (selAligned : FourVec cw) : List (VVal sp wp × α) → α → α
  | [], defaultVal => defaultVal
  | (pat, val) :: rest, defaultVal =>
    -- 将当前分支标签 `pat` 按统一上下文宽度 `cw` 与符号 `cs` 对齐后，与选择器 `selAligned` 做通配匹配；
    -- 严格按源码自上而下顺序优先命中首个匹配分支（First-match priority）
    let patAligned := (pat.resizeInCtx cs cw).vec
    MuxMergeable.bmux (FourVec.casezMatch selAligned patAligned) val (vcasezGo cs selAligned rest defaultVal)

@[simp] def vcasez {ss sp : Signedness} {ws wp : Nat} {α : Type} [MuxMergeable α]
    (sel : VVal ss ws)
    (branches : List (VVal sp wp × α))
    (defaultVal : α) : α :=
  -- 先统一计算 `sel` 与分支标签之间的共同比较符号与最大宽度，随后转入递归优先级链 `vcasezGo`
  let cs := VVal.combineSign ss sp
  let cw := FourVec.maxW ws wp
  let selAligned := (sel.resizeInCtx cs cw).vec
  vcasezGo cs selAligned branches defaultVal

/-- Verilog `casex (sel)` 带 `x`/`z`/`?` 双侧通配掩码的有序优先级多路分支（同样采用字段级 `bmux`，原生兼容 `bv_decide`）。 -/
@[simp] def vcasexGo {sp : Signedness} {cw wp : Nat} {α : Type} [MuxMergeable α]
    (cs : Signedness) (selAligned : FourVec cw) : List (VVal sp wp × α) → α → α
  | [], defaultVal => defaultVal
  | (pat, val) :: rest, defaultVal =>
    let patAligned := (pat.resizeInCtx cs cw).vec
    MuxMergeable.bmux (FourVec.casexMatch selAligned patAligned) val (vcasexGo cs selAligned rest defaultVal)

@[simp] def vcasex {ss sp : Signedness} {ws wp : Nat} {α : Type} [MuxMergeable α]
    (sel : VVal ss ws)
    (branches : List (VVal sp wp × α))
    (defaultVal : α) : α :=
  let cs := VVal.combineSign ss sp
  let cw := FourVec.maxW ws wp
  let selAligned := (sel.resizeInCtx cs cw).vec
  vcasexGo cs selAligned branches defaultVal

/-- 过程块内有界静态 `for` 循环展开辅助递归（索引自动编码为 32 位有符号四态 `integer`！）。 -/
@[simp] def vforAux {σ : Type} (start : Int) (step : Int) : Nat → σ → (integer → σ → σ) → σ
  | 0,     acc, _    => acc
  | k + 1, acc, body =>
    -- 将当前迭代整数 `start` 包装为 32 位二补数有符号四态 `integer`，执行一次循环体 `body idx acc` 后推进 `start + step`
    let idx : integer := VVal.ofInt 32 .signed start
    vforAux (start + step) step k (body idx acc) body

/-- Verilog 过程块有界静态 `for` 循环（例如 `for (i = 0; i < count; i = i + 1)`，循环变量 `i : integer`）：
    对于具体常数迭代次数 `count`，`simp` 会自动将其完全展开为无循环纯组合表达式，100% 兼容 `bv_decide`！ -/
@[simp] def vfor {σ : Type}
    (count : Nat) (init : σ) (body : integer → σ → σ)
    (start : Int := 0) (step : Int := 1) : σ :=
  vforAux start step count init body

/-- Verilog 过程块静态有界 `repeat (count) begin ... end` 循环展开原语。 -/
@[simp] def vrepeat {σ : Type} : Nat → σ → (σ → σ) → σ
  | 0,     acc, _    => acc
  | k + 1, acc, body => vrepeat k (body acc) body

/-- Verilog `generate for (genvar g = 0; g < count; g = g + 1)` 结构生成迭代辅助函数（循环变量 `g : genvar`）。 -/
@[simp] def generateForAux {α : Type} (start : genvar) : Nat → (genvar → α) → List α
  | 0,     _    => []
  | k + 1, body => body start :: generateForAux (start + 1) k body

/-- 生成 `count` 个按 `g : genvar`（`0 .. count - 1`）参数化的硬件单元或信号切片。 -/
@[simp] def generateFor {α : Type} (count : Nat) (body : genvar → α) (start : genvar := 0) : List α :=
  generateForAux start count body

/-- 使用 `genvar` 折叠构造位向量或级联生成网络（如 `generate for` 逐位重排连线）。 -/
@[simp] def generateFoldAux {σ : Type} (start : genvar) : Nat → σ → (genvar → σ → σ) → σ
  | 0,     acc, _    => acc
  | k + 1, acc, body => generateFoldAux (start + 1) k (body start acc) body

@[simp] def generateFold {σ : Type}
    (count : Nat) (init : σ) (body : genvar → σ → σ) (start : genvar := 0) : σ :=
  generateFoldAux start count init body

/-! ### 4. 多驱动三态总线（`tri` / `wire`）合并 -/

/-- 将多个驱动同一根三态总线 `tri w s` 的驱动源按 IEEE 1364 四态线网决议合并（无驱动时默认为全高阻 `'bz`）。 -/
def triBus {w : Nat} {s : Signedness} (drivers : List (Signal (VVal s w))) : tri w s :=
  -- 在每个周期 `t` 以全高阻浮空态 `allZ` 为单位元，将各驱动源的当拍输出逐一做 `FourVec.wireResolve` 线网决议
  fun t =>
    drivers.foldl
      (fun acc drv => ⟨FourVec.wireResolve acc.vec (drv t).vec⟩)
      (VVal.allZ w s)

end Verilog05
