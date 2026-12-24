/-
  Verilog05.Logic.Sequential
  第 3 阶段（时序逻辑部分）：实现改变时钟周期（`t ↦ t + 1`）的 Verilog-2005 同步/异步复位时序逻辑原语：
  - `HasInitX`：硬件寄存器默认上电全 `'bx` 初态类型类（忠实建模 ASIC 未复位寄存器初态）
  - `always_posedge` / `always_negedge`：同步边沿触发过程块（`always @(posedge clk)`，NBA `<=` 单步推进周期 `+1`）
  - `always_posedge_rst` / `always_posedge_rstn`：带异步高/低有效复位的边沿触发过程块（含第 0 拍与任意拍立即异步清零/置位语义）
  - `RegMem`：二维同步存储器/寄存器堆阵列（`reg [DW-1:0] mem [0:DEPTH-1]`）
  - 时序安全性质通用数学归纳定理（`always_posedge_invariant` 等）
-/
import Verilog05.Logic.Combinational

namespace Verilog05

/-! ### 1. 寄存器上电默认未知初态（Power-on `'bx`）类型类 -/

/-- 为单寄存器、多寄存器状态元组或存储器阵列提供上电未复位全 `'bx` 初态。 -/
class HasInitX (α : Type) where
  initX : α

instance : HasInitX Logic4 where
  initX := .vx

instance {w : Nat} : HasInitX (FourVec w) where
  initX := FourVec.allX w

instance {s : Signedness} {w : Nat} : HasInitX (VVal s w) where
  initX := VVal.allX w s

instance {α β : Type} [HasInitX α] [HasInitX β] : HasInitX (α × β) where
  initX := (HasInitX.initX, HasInitX.initX)

instance : HasInitX Unit where
  initX := ()

/-! ### 2. 同步边沿触发时序逻辑（`always @(posedge clk)` / `negedge clk`） -/

/-- 同步上升沿时序过程块（对照 `always @(posedge clk) begin ... end`）：
    - 第 `0` 拍（首个有效时钟沿到来前）：处于上电初态 `init`（默认全 `'bx`）；
    - 第 `t + 1` 拍：读取第 `t` 拍的旧寄存器状态 `prev` 与第 `t` 拍的输入信号，计算出下一拍新状态（严格改变周期 `+1`！）；
    - 支持 `α` 为单个 `VVal` 或多寄存器复合结构体/元组（自动实现多条非阻塞赋值 `<=` 并发读取旧值、同步原子更新！）。 -/
def always_posedge {α : Type} [HasInitX α]
    (next : Nat → α → α)
    (init : α := HasInitX.initX) : Signal α
  | 0     => init
  | t + 1 => next t (always_posedge next init t)

@[simp] theorem always_posedge_zero {α : Type} [HasInitX α]
    (next : Nat → α → α) (init : α) :
    always_posedge next init 0 = init := rfl

@[simp] theorem always_posedge_succ {α : Type} [HasInitX α]
    (next : Nat → α → α) (init : α) (t : Nat) :
    always_posedge next init (t + 1) = next t (always_posedge next init t) := rfl

/-- 同步下降沿时序过程块（单下降沿时钟域下周期推进语义与 `always_posedge` 同构）。 -/
abbrev always_negedge {α : Type} [HasInitX α]
    (next : Nat → α → α)
    (init : α := HasInitX.initX) : Signal α :=
  always_posedge next init

/-- 时序逻辑归纳不变式核心定理：
    若性质 `P` 在起始拍 `t₀`（例如第 0 拍复位结束后 `t₀ = 1`）成立，且在每个后续时钟沿 `t ≥ t₀` 均由 `next t` 保持，
    则 `P` 在整条无限时钟周期流 `∀ t ≥ t₀` 上恒成立！ -/
theorem always_posedge_invariant {α : Type} [HasInitX α]
    (P : α → Prop)
    (next : Nat → α → α)
    (init : α := HasInitX.initX)
    (t₀ : Nat := 0)
    (h_base : P (always_posedge next init t₀))
    (h_step : ∀ t, t ≥ t₀ → P (always_posedge next init t) → P (next t (always_posedge next init t))) :
    ∀ t, t ≥ t₀ → P (always_posedge next init t) := by
  intro t ht
  -- 对离散时钟周期 `t` 做自然数归纳（注意起始成立拍 `t₀` 可以大于 0，例如第 0 拍复位后从 `t₀ = 1` 起满足不变式）
  induction t with
  | zero =>
    -- 当 `t = 0` 且 `0 ≥ t₀` 时必有 `t₀ = 0`，直接化归为起始基例 `h_base`
    have h0 : t₀ = 0 := Nat.eq_zero_of_le_zero ht
    subst h0
    exact h_base
  | succ k ih =>
    -- 对 `t = k + 1 ≥ t₀` 分两种情形：
    -- (1) 若 `k ≥ t₀`：前驱拍 `k` 已进入不变式区间，由归纳假设 `ih hlt` 与单步保持引理 `h_step` 推进至 `k + 1`；
    -- (2) 若 `¬(t₀ ≤ k)`：结合 `k + 1 ≥ t₀` 必有 `t₀ = k + 1`，即当前拍恰好就是起始基例拍 `h_base`！
    by_cases hlt : t₀ ≤ k
    · rw [always_posedge_succ]
      exact h_step k hlt (ih hlt)
    · have heq : t₀ = k + 1 := by omega
      subst heq
      exact h_base

/-! ### 3. 带异步复位的边沿触发时序逻辑（`always @(posedge clk or posedge rst / negedge rst_n)`） -/

/-- 异步高有效复位辅助覆写器：当 `rstBit` 真值确定为 `1` 时强制置为 `resetState`；确定为 `0` 时取 `normalState`；真值为 `'bx` 时四态合并。 -/
@[simp] def applyAsyncRst {sr : Signedness} {wr : Nat} {α : Type} [MuxMergeable α]
    (rstBit : VVal sr wr) (resetState normalState : α) : α :=
  vif rstBit resetState normalState

/-- 异步高有效复位时序块（对照 `always @(posedge clk or posedge rst) if (rst) ... else ...`）：
    - 在第 `0` 拍：若 `rst 0` 有效，无需等待时钟沿即刻处于 `resetVal`；
    - 在第 `t + 1` 拍：既响应第 `t` 拍时钟沿采样到的复位/转移结果，又在 `rst (t + 1)` 有效时于当拍立即异步复位为 `resetVal`。 -/
def always_posedge_rst {sr : Signedness} {wr : Nat} {α : Type} [HasInitX α] [MuxMergeable α]
    (rst : Signal (VVal sr wr))
    (resetVal : α)
    (next : Nat → α → α)
    (init : α := HasInitX.initX) : Signal α
  -- 第 0 拍（尚未到来首个时钟上升沿）：若上电时异步 `rst 0` 已拉高，触发器异步置位/清零端直接生效为 `resetVal`
  | 0 => applyAsyncRst (rst 0) resetVal init
  | t + 1 =>
    -- 第 `t → t + 1` 上升沿到来瞬间的两阶段物理语义：
    -- (1) `atClock`：上升沿采样第 `t` 拍的 `rst t`（若当时处于复位则锁存 `resetVal`，否则锁存正常转移 `next t prev`）；
    -- (2) 外层 `applyAsyncRst (rst (t + 1))`：进入第 `t + 1` 拍后，若异步 `rst (t + 1)` 在该拍期间有效，无需等下一拍时钟沿即刻异步覆写为 `resetVal`！
    let prev    := always_posedge_rst rst resetVal next init t
    let atClock := applyAsyncRst (rst t) resetVal (next t prev)
    applyAsyncRst (rst (t + 1)) resetVal atClock

@[simp] theorem always_posedge_rst_zero {sr : Signedness} {wr : Nat} {α : Type}
    [HasInitX α] [MuxMergeable α]
    (rst : Signal (VVal sr wr)) (resetVal : α) (next : Nat → α → α) (init : α) :
    always_posedge_rst rst resetVal next init 0 = applyAsyncRst (rst 0) resetVal init := rfl

@[simp] theorem always_posedge_rst_succ {sr : Signedness} {wr : Nat} {α : Type}
    [HasInitX α] [MuxMergeable α]
    (rst : Signal (VVal sr wr)) (resetVal : α) (next : Nat → α → α) (init : α) (t : Nat) :
    always_posedge_rst rst resetVal next init (t + 1) =
      applyAsyncRst (rst (t + 1)) resetVal
        (applyAsyncRst (rst t) resetVal (next t (always_posedge_rst rst resetVal next init t))) := rfl

/-- 异步低有效复位时序块（对照流片最常见的 `always @(posedge clk or negedge rst_n) if (!rst_n) ... else ...`）。 -/
def always_posedge_rstn {sr : Signedness} {wr : Nat} {α : Type} [HasInitX α] [MuxMergeable α]
    (rst_n : Signal (VVal sr wr))
    (resetVal : α)
    (next : Nat → α → α)
    (init : α := HasInitX.initX) : Signal α :=
  always_posedge_rst (Signal.lnot rst_n) resetVal next init

@[simp] theorem always_posedge_rstn_zero {sr : Signedness} {wr : Nat} {α : Type}
    [HasInitX α] [MuxMergeable α]
    (rst_n : Signal (VVal sr wr)) (resetVal : α) (next : Nat → α → α) (init : α) :
    always_posedge_rstn rst_n resetVal next init 0 =
      applyAsyncRst (VVal.lnot (rst_n 0)) resetVal init := rfl

@[simp] theorem always_posedge_rstn_succ {sr : Signedness} {wr : Nat} {α : Type}
    [HasInitX α] [MuxMergeable α]
    (rst_n : Signal (VVal sr wr)) (resetVal : α) (next : Nat → α → α) (init : α) (t : Nat) :
    always_posedge_rstn rst_n resetVal next init (t + 1) =
      applyAsyncRst (VVal.lnot (rst_n (t + 1))) resetVal
        (applyAsyncRst (VVal.lnot (rst_n t)) resetVal
          (next t (always_posedge_rstn rst_n resetVal next init t))) := rfl

/-! ### 4. 二维存储器 / 寄存器堆阵列（`reg [DATA_W-1:0] mem [0:DEPTH-1]`） -/

/-- 容量为 `_depth`、字宽为 `dataW` 的四态存储阵列快照类型。 -/
def RegMem (_depth : Nat) (dataW : Nat) (s : Signedness := .unsigned) : Type :=
  Nat → VVal s dataW

instance {depth dataW : Nat} {s : Signedness} : HasInitX (RegMem depth dataW s) where
  initX := fun _ => VVal.allX dataW s

namespace RegMem

/-- 判断地址是否为非负索引：无符号地址恒为 `true`；有符号地址要求符号位 `msb = false`（防止二补数负地址如 `-2'sd1` 经 `.toNat` 回绕误命中高位表项）。 -/
@[simp] def addrNonNeg {addrW : Nat} {sa : Signedness} (addr : VVal sa addrW) : Bool :=
  match sa with
  | .unsigned => true
  | .signed   => !addr.vec.val.msb

/-- 四态地址读取 `mem[addr]`：地址含 `'bx`/`'bz`、为有符号负数（`< 0`）或越出 `[0, depth)` 时精确返回全 `'bx`。 -/
def read {depth dataW addrW : Nat} {s sa : Signedness}
    (mem : RegMem depth dataW s) (addr : VVal sa addrW) : VVal s dataW :=
  -- 仅当地址完全不含 `x`/`z`、非负且索引值落在 `[0, depth)` 内时返回对应表项，否则一律输出全 `'bx`
  if addr.isTwoState && addrNonNeg addr then
    let idx := addr.vec.val.toNat
    if idx < depth then mem idx else VVal.allX dataW s
  else
    VVal.allX dataW s

/-- 同步写使能更新 `if (wen) mem[waddr] <= wdata`：
    - `wen` 归约真值确定为 `0` 时原样保持 `mem`；
    - `wen` 归约真值确定为 `1` 且 `waddr` 为确定二值地址时，仅当地址非负且 `< depth` 才更新目标字（负越界与正越界写均被安全忽略）；
    - `wen` 归约真值为 `1'bx`，或 `wen` 归约真值为 `1` 且写地址含 `x`/`z` 时，保守将整块存储阵列污染为 `'bx`。 -/
def write {depth dataW addrW ew : Nat} {s sa se : Signedness}
    (mem : RegMem depth dataW s)
    (wen : VVal se ew) (waddr : VVal sa addrW) (wdata : VVal s dataW) : RegMem depth dataW s :=
  -- 将写使能浓缩为 1-bit 四态真值
  let enTruth := wen.redOr.vec
  if enTruth.xz == 0#1 then
    if enTruth.val == 0#1 then
      -- 分支 1：写使能确定为 `0`，整个存储阵列保持不变（即使此时 `waddr` 总线上有 `'bx` 也不会破坏存储器！）
      mem
    else if waddr.isTwoState then
      -- 分支 2：写使能确定为 `1` 且写地址为确定二值，仅当地址非负且 `idx < depth` 时更新目标字（负地址或超界写地址在硬件上均被安全忽略）
      let idx := waddr.vec.val.toNat
      fun i => if addrNonNeg waddr && i == idx && idx < depth then wdata else mem i
    else
      -- 分支 3：写使能确定为 `1` 但写地址含 `x`/`z`，地址译码器不确定激活哪一行，保守将全部表项污染为 `'bx`
      fun _ => VVal.allX dataW s
  else
    -- 分支 4：写使能本身为 `'bx`/`'bz`，无法确定是否发生写入，保守污染为 `'bx`
    fun _ => VVal.allX dataW s

end RegMem

end Verilog05
