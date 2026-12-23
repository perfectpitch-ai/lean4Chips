/-
  SyntaxTests.St05Mem2dAndTribus
  极端语法测试模块 05：对照 `cases/syntax_tests/verilog/st05_mem2d_and_tribus.v`
  覆盖要点：
  - [S1] 双读单写二维存储器端口 + 双驱动源三态总线端口
  - [S2] 解包二维存储阵列 `reg [7:0] rf_mem [0:3]`（映射为 `RegMem 4 8`）
  - [S3] `always_posedge` 内的 `for` 循环同步复位初始化与写使能索引更新 `RegMem.write`
  - [S4] 双端口异步组合读取 `RegMem.read`
  - [S5..S6] 多驱动三态总线 `tri [7:0] shared_bus`（映射为 `triBus`）与四态高阻检测 `=== 8'bzzzz_zzzz`
-/
import Verilog05.Prelude

open Verilog05

namespace SyntaxTests.St05Mem2dAndTribus

-- [S1] 原名信号端口束
structure St05In where
  rst    : wire 1
  we     : wire 1
  waddr  : wire 2
  wdata  : wire 8
  raddr0 : wire 2
  raddr1 : wire 2
  oe_a   : wire 1
  drv_a  : wire 8
  oe_b   : wire 1
  drv_b  : wire 8

structure St05Out where
  rdata0       : wire 8
  rdata1       : wire 8
  tri_bus_obs  : wire 8
  tri_is_highz : wire 1

-- [S2 & S3] 复位初始化表（`rf_mem[k] <= 8'hA0 + k`）与二维存储阵列单拍推进核
def rstInitMem : RegMem 4 8 :=
  fun i => if i < 4 then OfNat.ofNat (0xA0 + i) else VVal.allX 8

def memSeqNext (inp : St05In) (t : Nat) (mem : RegMem 4 8) : RegMem 4 8 :=
  if isTrue (inp.rst t) then
    rstInitMem
  else if isFalse (inp.rst t) then
    mem.write (inp.we t) (inp.waddr t) (inp.wdata t)
  else
    -- 当 `rst` 信号本身处于 `'bx`/`'bz` 不确定态时，整个寄存器堆保守污染为全 `'bx`
    HasInitX.initX

def st05_mem2d_and_tribus : Module St05In St05Out :=
  Module.mk fun inp =>
    -- [S2 & S3] `always @(posedge clk)` 驱动 4×8 二维寄存器堆 `rf_mem`
    let rf_mem : Signal (RegMem 4 8) :=
      always_posedge (memSeqNext inp)

    -- [S4] 双读端口连续赋值 `assign rdata0 = rf_mem[raddr0]; assign rdata1 = rf_mem[raddr1];`
    let rdata0 : wire 8 := assign (fun t => (rf_mem t).read (inp.raddr0 t))
    let rdata1 : wire 8 := assign (fun t => (rf_mem t).read (inp.raddr1 t))

    -- [S5] 多驱动三态线网 `tri [7:0] shared_bus` 与两条独立的三态驱动源
    let drv_sig_a : wire 8 := assign (fun t => (inp.oe_a t) ?ᵥ (inp.drv_a t) : VVal.allZ 8)
    let drv_sig_b : wire 8 := assign (fun t => (inp.oe_b t) ?ᵥ (inp.drv_b t) : VVal.allZ 8)
    let shared_bus : tri 8 := triBus [drv_sig_a, drv_sig_b]

    -- [S6] 三态总线观测与高阻全等判定 `shared_bus === 8'bzzzz_zzzz`
    let tri_bus_obs  : wire 8 := assign shared_bus
    let tri_is_highz : wire 1 := assign (fun t => (shared_bus t) ===ᵥ VVal.allZ 8)

    { rdata0, rdata1, tri_bus_obs, tri_is_highz }

/-! ### 形式化验证：二维 RAM 写后读/地址隔离定理与三态总线四态冲突决议定理（零 `sorry`） -/

/-- 定理 1（二维 `RegMem 4 8` 跨拍写后读命中与异址无干扰隔离定理）：
    在任意周期 `t`（非复位 `rst t = 0` 且写使能 `we t = 1`，写地址与读地址均为确定 2-bit 二值）：
    1. 若下一拍端口 0 读同一地址（`raddr0 (t + 1) = waddr t`），必精确读出刚写入的任意四态字 `wdata t`；
    2. 若下一拍端口 1 读不同地址（`raddr1 (t + 1) ≠ waddr t`），必原样保持第 `t` 拍旧存储内容不受干扰！ -/
theorem st05_mem2d_raw_and_isolation_spec (inp : St05In) (t : Nat)
    (h_rst  : inp.rst t = 0)
    (h_we   : inp.we t = 1)
    (h_wa2  : (inp.waddr t).isTwoState = true)
    (h_r0_eq : inp.raddr0 (t + 1) = inp.waddr t)
    (h_r1_2  : (inp.raddr1 (t + 1)).isTwoState = true)
    (h_r1_ne : (inp.raddr1 (t + 1)).valOf ≠ (inp.waddr t).valOf) :
    let u := Module.instantiate "u_st05" st05_mem2d_and_tribus inp
    u.rdata0 (t + 1) = inp.wdata t ∧
    u.rdata1 (t + 1) = ((always_posedge (memSeqNext inp) HasInitX.initX t).read (inp.raddr1 (t + 1))) := by
  dsimp only [Module.instantiate, st05_mem2d_and_tribus, assign]
  simp only [VVal.assignTo_self, always_posedge_succ, memSeqNext, h_rst, h_we]
  -- 展开 `isTrue 0 = false` 与 `isFalse 0 = true`，进入 `RegMem.write` 与 `RegMem.read`
  have h_it : isTrue (0 : VVal .unsigned 1) = false := by decide
  have h_if : isFalse (0 : VVal .unsigned 1) = true := by decide
  rw [h_it, h_if]
  simp only [Bool.false_eq_true, ↓reduceIte, h_r0_eq]
  generalize always_posedge (memSeqNext inp) HasInitX.initX t = mem0
  have h_wa_lt  : (inp.waddr t).vec.val.toNat < 4 := (inp.waddr t).vec.val.isLt
  have h_r1_lt  : (inp.raddr1 (t + 1)).vec.val.toNat < 4 := (inp.raddr1 (t + 1)).vec.val.isLt
  simp only [VVal.isTwoState, FourVec.isTwoState, beq_iff_eq] at h_wa2 h_r1_2
  constructor
  · -- 分支 1：同址写后读 `raddr0 (t + 1) = waddr t`
    simp [RegMem.read, RegMem.write, h_wa2, h_wa_lt]
  · -- 分支 2：异址读不受干扰 `raddr1 (t + 1) ≠ waddr t`
    have h_idx_ne : (inp.raddr1 (t + 1)).vec.val.toNat ≠ (inp.waddr t).vec.val.toNat := by
      intro h_eq
      exact h_r1_ne (BitVec.eq_of_toNat_eq h_eq)
    simp [RegMem.read, RegMem.write, h_wa2, h_r1_2, h_wa_lt, h_r1_lt, h_idx_ne]

/-- 定理 2（三态总线 `triBus` 四态决议完备定理：高阻悬浮、单源独占透传与双源冲突逐位产 `'bx`）：
    对任意周期 `t` 及任意二值驱动数据 `drv_a, drv_b`：
    1. 双关断（`oe_a = 0, oe_b = 0`）：总线处于全高阻 `8'bzzzz_zzzz` 且 `tri_is_highz = 1`；
    2. 单使能（`oe_a = 1, oe_b = 0`）：总线无损透传 `drv_a` 且 `tri_is_highz = 0`；
    3. 双使能总线竞争（`oe_a = 1, oe_b = 1`）：两驱动值一致的位保持原二值，**不一致的冲突位精确变为 `'bx`**（`xz = drv_a ^ drv_b`）！ -/
theorem st05_tribus_resolution_and_contention_spec (inp : St05In) (t : Nat)
    (h_da2 : (inp.drv_a t).isTwoState = true)
    (h_db2 : (inp.drv_b t).isTwoState = true) :
    let u := Module.instantiate "u_st05" st05_mem2d_and_tribus inp
    (inp.oe_a t = 0 → inp.oe_b t = 0 →
      u.tri_bus_obs t = VVal.allZ 8 ∧ u.tri_is_highz t = 1) ∧
    (inp.oe_a t = 1 → inp.oe_b t = 0 →
      u.tri_bus_obs t = inp.drv_a t ∧ u.tri_is_highz t = 0) ∧
    (inp.oe_a t = 1 → inp.oe_b t = 1 →
      (u.tri_bus_obs t).xzOf = ((inp.drv_a t).valOf ^^^ (inp.drv_b t).valOf) ∧
      ((u.tri_bus_obs t).valOf &&& ~~~(u.tri_bus_obs t).xzOf) =
        ((inp.drv_a t).valOf &&& (inp.drv_b t).valOf)) := by
  dsimp only [Module.instantiate, st05_mem2d_and_tribus, triBus, List.foldl, assign]
  revert h_da2 h_db2
  generalize inp.drv_a t = da
  generalize inp.drv_b t = db
  generalize inp.oe_a t  = oea
  generalize inp.oe_b t  = oeb
  rcases da with ⟨⟨av, ax⟩⟩
  rcases db with ⟨⟨bv, bx⟩⟩
  intro h_da2 h_db2
  refine ⟨?_, ?_, ?_⟩
  · intro ha hb; subst ha; subst hb; v05_decide
  · intro ha hb; subst ha; subst hb; v05_decide
  · intro ha hb; subst ha; subst hb; v05_decide

end SyntaxTests.St05Mem2dAndTribus
