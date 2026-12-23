/-
  ModuleCases.ServBufreg
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 5：
  对照 `cases/verilog/serv_bufreg.v`（并验证与 `GoldenCases.ServBufreg` 的全轨迹等价性）。

  架构优势凸显：
  在 `GoldenCases` 中，由于 `VModule` 将内部寄存器结构体暴露在模块类型签名中，导致 `generate if (W == 1) ... else if (W == 4)`
  内带局部寄存器（`lsb`, `data_tail`）时不得不拆成两个不同签名的函数；
  而在本文件采用顶层 `Module (BufregIn W) (BufregOut W)` 后，内部 `reg` 完美封装在模块体内部，
  **用单一参数化定义 `serv_bufreg (MDU) (W)` 即可同时统一表达 `W = 1` 与 `W = 4` 两个硬件生成分支**！
-/
import Verilog05.Prelude
import GoldenCases.ServBufreg

open Verilog05

namespace ModuleCases.ServBufreg

/-! ### 1. 统一参数化原名信号端口束 -/

structure BufregIn (W : parameter := 1) where
  i_cnt0           : wire 1
  i_cnt1           : wire 1
  i_cnt_done       : wire 1
  i_en             : wire 1
  i_init           : wire 1
  i_mdu_op         : wire 1
  i_rs1_en         : wire 1
  i_imm_en         : wire 1
  i_clr_lsb        : wire 1
  i_shift_op       : wire 1
  i_right_shift_op : wire 1
  i_shamt          : wire 3
  i_sh_signed      : wire 1
  i_rs1            : wire W
  i_imm            : wire W

structure BufregOut (W : parameter := 1) where
  o_lsb      : wire 2
  o_q        : wire W
  o_dbus_adr : wire 32
  o_ext_rs1  : wire 32

/-! ### 2. 以单一参数化 `Module` 统一承载 `W = 1` 与 `W = 4` 生成分支的 `serv_bufreg` -/

/-- 串行加法器纯组合求值辅助函数（在当拍给定进位寄存器 `c_r_v` 下求 `{c, q}`）。 -/
@[simp] def bufregSerialAdd (W : parameter) (inp : BufregIn W) (t : Nat)
    (c_r_v : VVal .unsigned W) : VVal .unsigned 1 × VVal .unsigned W :=
  let clr_lsb0 : VVal .unsigned 1 := (inp.i_cnt0 t) &&& (inp.i_clr_lsb t)
  let clr_lsb  : VVal .unsigned W := VVal.assignTo W .unsigned clr_lsb0
  let term1 : VVal .unsigned (1 + W) :=
    (0 : VVal .unsigned 1) ++ ((inp.i_rs1 t) &&& repBit W (inp.i_rs1_en t))
  let term2 : VVal .unsigned (1 + W) :=
    (0 : VVal .unsigned 1) ++ ((inp.i_imm t) &&& repBit W (inp.i_imm_en t) &&& (~~~clr_lsb))
  let sumW1 : VVal .unsigned (1 + W) := VVal.add3Ctx term1 term2 c_r_v (1 + W)
  VVal.splitHiLo 1 W sumW1

/-- 进位寄存器单拍推进核。 -/
@[simp] def bufregCrNext (W : parameter) (inp : BufregIn W) (t : Nat)
    (prev_cr : VVal .unsigned W) : VVal .unsigned W :=
  let (c_t, _) := bufregSerialAdd W inp t prev_cr
  VVal.updateBit 0 (0 : VVal .unsigned W) (c_t &&& (inp.i_en t))

/-- `W = 4` 分支移位与局部寄存器单拍推进核。 -/
@[simp] def bufregW4Next {W : parameter} (h4 : W = 4) (inp : BufregIn W) (q : wire W) (t : Nat)
    (prev : VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3) :
    VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3 :=
  let q4 : VVal .unsigned 4 := VVal.castWidth h4 (q t)
  let next_lsb : VVal .unsigned 2 :=
    (inp.i_en t) ?ᵥ ((inp.i_cnt0 t) ?ᵥ q4⟦1 : 0⟧ : prev.2.1) : prev.2.1
  let fill4 : VVal .unsigned 4 :=
    (inp.i_init t) ?ᵥ q4 : repBit 4 ((inp.i_sh_signed t) &&& (prev.1⟦31⟧))
  let next_data : VVal .unsigned 32 :=
    (inp.i_en t) ?ᵥ (fill4 ++ prev.1⟦31 : 4⟧) : prev.1
  let next_tail : VVal .unsigned 3 :=
    (inp.i_en t) ?ᵥ (prev.1⟦3 : 1⟧ &&& repBit 3 (~~~(inp.i_cnt_done t))) : prev.2.2
  (next_data, next_lsb, next_tail)

def serv_bufreg (MDU : VVal .unsigned 1 := 0) (W : parameter := 1) :
    Module (BufregIn W) (BufregOut W) :=
  Module.mk fun inp =>
    -- [Seq 1] 顶层共享进位寄存器 `reg [B:0] c_r;`
    let c_r : reg W := always_posedge (bufregCrNext W inp)

    -- [Comb] 串行加法器输出线网 `wire c; wire [B:0] q;`
    let q : wire W := assign (fun t => (bufregSerialAdd W inp t (c_r t)).2)

    -- [Generate] `if (W == 1) ... else if (W == 4) ...`
    if h1 : W = 1 then
      -- ==================== 分支 1: gen_w_eq_1 ====================
      let data : reg 32 :=
        always_posedge fun t prev_data =>
          let q1 : VVal .unsigned 1 := VVal.castWidth h1 (q t)
          let fill_hi    : VVal .unsigned 1  := (inp.i_init t) ?ᵥ q1 : ((prev_data⟦31⟧) &&& (inp.i_sh_signed t))
          let hi_shifted : VVal .unsigned 30 := fill_hi ++ prev_data⟦31 : 3⟧
          let after_hi   : VVal .unsigned 32 := (inp.i_en t) ?ᵥ VVal.updateHiLo 31 2 prev_data hi_shifted : prev_data
          let lo_en      : VVal .unsigned 1  := (inp.i_init t) ?ᵥ ((inp.i_cnt0 t) ||| (inp.i_cnt1 t)) : (inp.i_en t)
          let fill_lo    : VVal .unsigned 1  := (inp.i_init t) ?ᵥ q1 : prev_data⟦2⟧
          let lo_shifted : VVal .unsigned 2  := fill_lo ++ prev_data⟦1⟧
          lo_en ?ᵥ VVal.updateHiLo 1 0 after_hi lo_shifted : after_hi

      let o_lsb : wire 2 :=
        assign (fun t => (MDU &&& (inp.i_mdu_op t)) ?ᵥ (0 : VVal .unsigned 2) : (data t)⟦1 : 0⟧)
      let o_q : wire W :=
        assign (fun t => VVal.castWidth h1.symm (((data t)⟦0⟧) &&& (inp.i_en t)))
      let o_dbus_adr : wire 32 :=
        assign (fun t => (data t)⟦31 : 2⟧ ++ (0 : VVal .unsigned 2))
      let o_ext_rs1 : wire 32 :=
        assign data
      { o_lsb, o_q, o_dbus_adr, o_ext_rs1 }

    else if h4 : W = 4 then
      -- ==================== 分支 2: gen_lsb_w_4（封装分支局部 `reg`：`lsb`, `data_tail`） ====================
      let w4_regs : Signal (VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3) :=
        always_posedge (bufregW4Next h4 inp q)

      let data      : reg 32 := fun t => (w4_regs t).1
      let lsb       : reg 2  := fun t => (w4_regs t).2.1
      let data_tail : reg 3  := fun t => (w4_regs t).2.2

      let shift_amount : wire 3 :=
        assign fun t =>
          let sh_low2 : VVal .unsigned 2 := (inp.i_shamt t)⟦1 : 0⟧
          (!ᵥ (inp.i_shift_op t)) ?ᵥ (3 : VVal .unsigned 3) :
            ((inp.i_right_shift_op t) ?ᵥ ((3 : VVal .unsigned 3) + ((0 : VVal .unsigned 1) ++ sh_low2)) :
              ((0 : VVal .unsigned 1) ++ (~~~sh_low2)))

      let muxdata : wire 10 := assign (fun t => (data t)⟦6 : 0⟧ ++ (data_tail t))
      let muxout  : wire 4  := assign (fun t => (muxdata t)⟦((0 : VVal .unsigned 1) ++ (shift_amount t)) +: 4⟧)

      let o_lsb : wire 2 :=
        assign (fun t => (MDU &&& (inp.i_mdu_op t)) ?ᵥ (0 : VVal .unsigned 2) : (lsb t))
      let o_q : wire W :=
        assign (fun t => VVal.castWidth h4.symm ((inp.i_en t) ?ᵥ (muxout t) : (0 : VVal .unsigned 4)))
      let o_dbus_adr : wire 32 :=
        assign (fun t => (data t)⟦31 : 2⟧ ++ (0 : VVal .unsigned 2))
      let o_ext_rs1 : wire 32 :=
        assign data
      { o_lsb, o_q, o_dbus_adr, o_ext_rs1 }

    else
      -- 非 SERV 标准宽度占位默认零输出
      { o_lsb      := Signal.const 0
        o_q        := Signal.const 0
        o_dbus_adr := Signal.const 0
        o_ext_rs1  := Signal.const 0 }

/-! ### 3. 基于 `Module` 端口信号流的形式化规格证明与 Golden 全轨迹等价证明（零 `sorry`） -/

/-- 定理 1（任意周期 `t` 总线字地址恒对齐安全不变式，`W = 1` 与 `W = 4` 同时成立！）：
    即便在 `t = 0` 内部寄存器全为上电 `'bx` 时，`o_dbus_adr[1:0]` 在所有周期恒为确定 `2'b00`！ -/
theorem serv_bufreg_mod_word_aligned_spec (inp1 : BufregIn 1) (inp4 : BufregIn 4) (t : Nat) :
    let u1 := Module.instantiate "u_br1" (serv_bufreg 1 1) inp1
    let u4 := Module.instantiate "u_br4" (serv_bufreg 1 4) inp4
    (u1.o_dbus_adr t)⟦1 : 0⟧ = 0 ∧
    (u4.o_dbus_adr t)⟦1 : 0⟧ = 0 := by
  dsimp only
  simp only [Module.instantiate, serv_bufreg, ↓reduceDIte, Nat.reduceEqDiff, assign]
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 32) = d1_t
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3) = st4_t
  rcases d1_t with ⟨⟨d1v, d1x⟩⟩
  rcases st4_t with ⟨⟨⟨d4v, d4x⟩⟩, _, _⟩
  v05_decide

/-- 定理 2（`W = 4` 跨周期黑盒时序属性 — 移位推进与动态 `+:` 桶形抽头对齐规格）：
    在任意周期 `t` 执行串行移位（`i_en t = 1, i_init t = 0`）：
    1. 下一拍并行快照输出 `u.o_ext_rs1 (t + 1)` 严格等于当拍 `u.o_ext_rs1 t` 的 4-bit 逻辑/算术右移；
    2. 当拍串行切片输出 `u.o_q t` 在右移模式下精确从 `u.o_ext_rs1 t` 中按 `i_shamt[1:0]` 抽出 4-bit 对齐窗口！ -/
theorem serv_bufreg_mod_w4_shift_and_tap_spec (inp : BufregIn 4) (t : Nat)
    (h_en   : inp.i_en t = 1)
    (h_init : inp.i_init t = 0)
    (h_sh2  : (inp.i_shamt t).isTwoState = true)
    (h_ss2  : (inp.i_sh_signed t).isTwoState = true) :
    let u := Module.instantiate "u_br4" (serv_bufreg 0 4) inp
    ((u.o_ext_rs1 t).isTwoState = true →
      (u.o_ext_rs1 (t + 1)).valOf =
        (bif (inp.i_sh_signed t).valOf == 1#1
         then (u.o_ext_rs1 t).valOf.sshiftRight 4
         else (u.o_ext_rs1 t).valOf >>> 4)) ∧
    ((u.o_ext_rs1 t).isTwoState = true →
      inp.i_shift_op t = 1 → inp.i_right_shift_op t = 1 →
      (u.o_q t).valOf = (((u.o_ext_rs1 t).valOf >>> ((inp.i_shamt t).valOf.extractLsb' 0 2)).extractLsb' 0 4)) := by
  dsimp only [Module.instantiate, serv_bufreg]
  simp only [↓reduceDIte, Nat.reduceEqDiff, assign, always_posedge_succ, bufregW4Next]
  rw [h_en, h_init]
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 32 × VVal .unsigned 2 × VVal .unsigned 3) = st4_t
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 4) = cr_t
  revert h_sh2 h_ss2
  generalize inp.i_shamt t           = shamt_t
  generalize inp.i_sh_signed t       = ssig_t
  generalize inp.i_shift_op t        = sop_t
  generalize inp.i_right_shift_op t  = rsop_t
  rcases st4_t with ⟨⟨⟨dv, dx⟩⟩, ⟨⟨lv, lx⟩⟩, ⟨⟨tv, tx⟩⟩⟩
  rcases shamt_t with ⟨⟨shv, shx⟩⟩
  rcases ssig_t  with ⟨⟨ssv, ssx⟩⟩
  intro h_sh2 h_ss2
  constructor
  · intro hd2; v05_decide
  · intro hd2 hsop hrsop; subst hsop; subst hrsop; v05_decide

/-- 定理 3（`W = 4` 分支与 `GoldenCases.ServBufreg.serv_bufreg_w4` 在无限时钟周期 `∀ t : Nat` 上的全轨迹严格等价）： -/
theorem serv_bufreg_w4_equiv_golden (MDU : VVal .unsigned 1)
    (s_in : Signal (GoldenCases.ServBufreg.BufregIn 4)) :
    let inp : BufregIn 4 :=
      { i_cnt0           := fun t => (s_in t).i_cnt0
        i_cnt1           := fun t => (s_in t).i_cnt1
        i_cnt_done       := fun t => (s_in t).i_cnt_done
        i_en             := fun t => (s_in t).i_en
        i_init           := fun t => (s_in t).i_init
        i_mdu_op         := fun t => (s_in t).i_mdu_op
        i_rs1_en         := fun t => (s_in t).i_rs1_en
        i_imm_en         := fun t => (s_in t).i_imm_en
        i_clr_lsb        := fun t => (s_in t).i_clr_lsb
        i_shift_op       := fun t => (s_in t).i_shift_op
        i_right_shift_op := fun t => (s_in t).i_right_shift_op
        i_shamt          := fun t => (s_in t).i_shamt
        i_sh_signed      := fun t => (s_in t).i_sh_signed
        i_rs1            := fun t => (s_in t).i_rs1
        i_imm            := fun t => (s_in t).i_imm }
    let u := (serv_bufreg MDU 4).inst inp
    let g := (GoldenCases.ServBufreg.serv_bufreg_w4 MDU).run s_in
    ∀ t : Nat,
      u.o_lsb t      = (g t).o_lsb ∧
      u.o_q t        = (g t).o_q ∧
      u.o_dbus_adr t = (g t).o_dbus_adr ∧
      u.o_ext_rs1 t  = (g t).o_ext_rs1 := by
  intro inp u g
  let crSig := always_posedge (bufregCrNext 4 inp) HasInitX.initX
  let qSig : wire 4 := assign (fun t => (bufregSerialAdd 4 inp t (crSig t)).2)
  let w4Sig := always_posedge (bufregW4Next rfl inp qSig) HasInitX.initX
  have h_clr : ∀ (a b : VVal .unsigned 1),
      VVal.assignTo 4 .unsigned (a &&& b) = ((0 : VVal .unsigned 3) ++ (a &&& b)) := by
    intro ⟨⟨av, ax⟩⟩ ⟨⟨bv, bx⟩⟩; v05_decide
  have h_st : ∀ t : Nat,
      let gst := (GoldenCases.ServBufreg.serv_bufreg_w4 MDU).stateStream s_in t
      crSig t = gst.c_r ∧ w4Sig t = (gst.data, gst.lsb, gst.data_tail) := by
    intro t
    induction t with
    | zero => exact ⟨rfl, rfl⟩
    | succ k ih =>
      have ih1 := ih.1
      have ih2 := ih.2
      dsimp only [crSig, w4Sig] at ih1 ih2 ⊢
      constructor
      · simp only [always_posedge_succ, VModule.stateStream_succ,
                   GoldenCases.ServBufreg.serv_bufreg_w4, VModule.mkSeq, VModule.step,
                   bufregCrNext, bufregSerialAdd]
        rw [ih1, h_clr]
        rfl
      · rw [always_posedge_succ, ih2]
        simp only [VModule.stateStream_succ,
                   GoldenCases.ServBufreg.serv_bufreg_w4, VModule.mkSeq, VModule.step,
                   bufregW4Next, qSig, assign, VVal.assignTo_self, bufregSerialAdd,
                   VVal.castWidth, FourVec.cast, BitVec.cast_eq]
        dsimp only [crSig]
        rw [ih1, h_clr]
        rfl
  intro t
  have ⟨_, hw4⟩ := h_st t
  dsimp only [w4Sig, qSig, crSig] at hw4
  dsimp only [u, g, serv_bufreg, GoldenCases.ServBufreg.serv_bufreg_w4, VModule.run, VModule.mkSeq, VModule.out]
  simp only [↓reduceDIte, Nat.reduceEqDiff]
  dsimp only [assign]
  simp only [VVal.castWidth, FourVec.cast, BitVec.cast_eq, VVal.assignTo_self]
  rw [hw4]
  exact ⟨rfl, rfl, rfl, rfl⟩

end ModuleCases.ServBufreg
