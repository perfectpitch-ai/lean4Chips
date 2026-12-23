/-
  ModuleCases.AxisCrosspoint
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 9：
  对照 `cases/verilog/axis_crosspoint.v`（并验证与 `GoldenCases.AxisCrosspoint` 的全轨迹等价性）。

  自顶向下调用链核验：
  - 顶层：`def axis_crosspoint ... : Module CrosspointIn CrosspointOut`；
  - 端口层：9 路输入打包总线 `wire` 与 7 路输出打包总线 `wire`；
  - 内部逻辑层：`always_posedge`（含 `vfor 4` `integer` 循环与动态 `+:` 切片读写）驱动全部 15 路流水线 `reg`，
    7 条 `assign`（结合 `generateIf` 参数门控）驱动输出 `wire` 总线。
-/
import Verilog05.Prelude
import GoldenCases.AxisCrosspoint

open Verilog05

namespace ModuleCases.AxisCrosspoint

open GoldenCases.AxisCrosspoint (CrosspointState)

/-! ### 1. 原名信号级端口定义（4×4, `DATA_WIDTH = 8`） -/

structure CrosspointIn where
  rst           : wire 1
  s_axis_tdata  : wire 32
  s_axis_tkeep  : wire 4
  s_axis_tvalid : wire 4
  s_axis_tlast  : wire 4
  s_axis_tid    : wire 32
  s_axis_tdest  : wire 32
  s_axis_tuser  : wire 4
  select        : wire 8

structure CrosspointOut where
  m_axis_tdata  : wire 32
  m_axis_tkeep  : wire 4
  m_axis_tvalid : wire 4
  m_axis_tlast  : wire 4
  m_axis_tid    : wire 32
  m_axis_tdest  : wire 32
  m_axis_tuser  : wire 4

/-! ### 2. 以 `Module` + `always_posedge` + `vfor` + `assign` 构建的 `axis_crosspoint` -/

instance : HasInitX CrosspointState where
  initX :=
    { s_axis_tdata_reg  := HasInitX.initX, s_axis_tkeep_reg  := HasInitX.initX,
      s_axis_tvalid_reg := HasInitX.initX, s_axis_tlast_reg  := HasInitX.initX,
      s_axis_tid_reg    := HasInitX.initX, s_axis_tdest_reg  := HasInitX.initX,
      s_axis_tuser_reg  := HasInitX.initX,
      m_axis_tdata_reg  := HasInitX.initX, m_axis_tkeep_reg  := HasInitX.initX,
      m_axis_tvalid_reg := HasInitX.initX, m_axis_tlast_reg  := HasInitX.initX,
      m_axis_tid_reg    := HasInitX.initX, m_axis_tdest_reg  := HasInitX.initX,
      m_axis_tuser_reg  := HasInitX.initX, select_reg        := HasInitX.initX }

@[simp] def crosspointDeclInit : CrosspointState :=
  { s_axis_tdata_reg  := 0, s_axis_tkeep_reg  := 0, s_axis_tvalid_reg := 0,
    s_axis_tlast_reg  := 0, s_axis_tid_reg    := 0, s_axis_tdest_reg  := 0,
    s_axis_tuser_reg  := 0,
    m_axis_tdata_reg  := 0, m_axis_tkeep_reg  := 0, m_axis_tvalid_reg := 0,
    m_axis_tlast_reg  := 0, m_axis_tid_reg    := 0, m_axis_tdest_reg  := 0,
    m_axis_tuser_reg  := 0, select_reg        := 0 }

@[simp] def crosspointSeqNext (inp : CrosspointIn) (t : Nat) (s : CrosspointState) : CrosspointState :=
  let DATA_W : integer := VVal.ofInt 32 .signed 8
  let CL_S   : integer := VVal.ofInt 32 .signed 2
  -- Stage 2：遍历 4 个输出主通道 `i = 0..3`，根据上一拍锁存的 `select_reg[i*2 +: 2]` 从 Stage-1 寄存器动态 `+:` 抽出对应源通道切片
  let routed :=
    vfor 4
      ( s.m_axis_tdata_reg, s.m_axis_tkeep_reg, s.m_axis_tvalid_reg,
        s.m_axis_tlast_reg, s.m_axis_tid_reg,   s.m_axis_tdest_reg, s.m_axis_tuser_reg )
      fun (i : integer) (acc_d, acc_k, acc_v, acc_l, acc_id, acc_dst, acc_u) =>
        let sel_base : integer := i * CL_S
        let sel_i    : VVal .unsigned 2 := s.select_reg⟦sel_base +: 2⟧
        -- 注意：2-bit `sel_i` 乘以 32-bit `DATA_WIDTH` 必须在 32-bit 上下文求值（避免 2-bit 溢出截断）
        let src_byte_off : VVal .unsigned 32 := VVal.mulCtx sel_i DATA_W 32
        let dst_byte_off : integer           := i * DATA_W
        ( VVal.updatePlusSlice 8 acc_d   dst_byte_off (s.s_axis_tdata_reg⟦src_byte_off +: 8⟧),
          VVal.updatePlusSlice 1 acc_k   i            (s.s_axis_tkeep_reg⟦sel_i +: 1⟧),
          VVal.updatePlusSlice 1 acc_v   i            (s.s_axis_tvalid_reg.bit sel_i),
          VVal.updatePlusSlice 1 acc_l   i            (s.s_axis_tlast_reg.bit  sel_i),
          VVal.updatePlusSlice 8 acc_id  dst_byte_off (s.s_axis_tid_reg⟦src_byte_off +: 8⟧),
          VVal.updatePlusSlice 8 acc_dst dst_byte_off (s.s_axis_tdest_reg⟦src_byte_off +: 8⟧),
          VVal.updatePlusSlice 1 acc_u   i            (s.s_axis_tuser_reg⟦sel_i +: 1⟧) )
  let (m_d, m_k, m_v, m_l, m_id, m_dst, m_u) := routed
  -- Stage 1 输入打拍与局部控制复位（仅 `s_axis_tvalid_reg`、`m_axis_tvalid_reg`、`select_reg` 受 `rst` 清零）
  { s_axis_tdata_reg  := inp.s_axis_tdata t
    s_axis_tkeep_reg  := inp.s_axis_tkeep t
    s_axis_tvalid_reg := (inp.rst t) ?ᵥ (0 : VVal .unsigned 4) : (inp.s_axis_tvalid t)
    s_axis_tlast_reg  := inp.s_axis_tlast t
    s_axis_tid_reg    := inp.s_axis_tid t
    s_axis_tdest_reg  := inp.s_axis_tdest t
    s_axis_tuser_reg  := inp.s_axis_tuser t
    m_axis_tdata_reg  := m_d
    m_axis_tkeep_reg  := m_k
    m_axis_tvalid_reg := (inp.rst t) ?ᵥ (0 : VVal .unsigned 4) : m_v
    m_axis_tlast_reg  := m_l
    m_axis_tid_reg    := m_id
    m_axis_tdest_reg  := m_dst
    m_axis_tuser_reg  := m_u
    select_reg        := (inp.rst t) ?ᵥ (0 : VVal .unsigned 8) : (inp.select t) }

def axis_crosspoint
    (KEEP_ENABLE : parameter Bool := false)
    (LAST_ENABLE : parameter Bool := true)
    (ID_ENABLE   : parameter Bool := false)
    (DEST_ENABLE : parameter Bool := false)
    (USER_ENABLE : parameter Bool := true) :
    Module CrosspointIn CrosspointOut :=
  Module.mk fun inp =>
    -- [Seq] 对照 `always @(posedge clk)` 两级流水与 `for (i = 0; i < 4; i = i + 1)` 动态 `+:` 交叉路由
    let seq_regs : Signal CrosspointState :=
      always_posedge (crosspointSeqNext inp) crosspointDeclInit

    -- 投影出 Stage-2 输出寄存器原名 `reg` 信号
    let m_axis_tdata_reg  : reg 32 := fun t => (seq_regs t).m_axis_tdata_reg
    let m_axis_tkeep_reg  : reg 4  := fun t => (seq_regs t).m_axis_tkeep_reg
    let m_axis_tvalid_reg : reg 4  := fun t => (seq_regs t).m_axis_tvalid_reg
    let m_axis_tlast_reg  : reg 4  := fun t => (seq_regs t).m_axis_tlast_reg
    let m_axis_tid_reg    : reg 32 := fun t => (seq_regs t).m_axis_tid_reg
    let m_axis_tdest_reg  : reg 32 := fun t => (seq_regs t).m_axis_tdest_reg
    let m_axis_tuser_reg  : reg 4  := fun t => (seq_regs t).m_axis_tuser_reg

    -- [Comb Outputs] 对照 7 条输出 `assign` 语句
    let tie_ones4 : wire 4  := Signal.const (VVal.allOnes 4 .unsigned)
    let tie_zero32 : wire 32 := Signal.const 0
    let tie_zero4  : wire 4  := Signal.const 0

    let m_axis_tdata  : wire 32 := assign m_axis_tdata_reg
    let m_axis_tkeep  : wire 4  := generateIf KEEP_ENABLE (assign m_axis_tkeep_reg) tie_ones4
    let m_axis_tvalid : wire 4  := assign m_axis_tvalid_reg
    let m_axis_tlast  : wire 4  := generateIf LAST_ENABLE (assign m_axis_tlast_reg) tie_ones4
    let m_axis_tid    : wire 32 := generateIf ID_ENABLE   (assign m_axis_tid_reg)   tie_zero32
    let m_axis_tdest  : wire 32 := generateIf DEST_ENABLE (assign m_axis_tdest_reg) tie_zero32
    let m_axis_tuser  : wire 4  := generateIf USER_ENABLE (assign m_axis_tuser_reg) tie_zero4
    { m_axis_tdata, m_axis_tkeep, m_axis_tvalid, m_axis_tlast, m_axis_tid, m_axis_tdest, m_axis_tuser }

/-! ### 3. 基于 `Module` 端口信号流的跨周期流水线形式化证明与 Golden 等价证明（零 `sorry`） -/

/-- 定理 1（纯信号级黑盒两拍流水线 `t ↦ t + 2` 全 4×4 通道路由等价定理）：
    对**任意时刻 `t : Nat`** 及任意输入信号束 `inp`：
    只要第 `t` 拍与第 `t + 1` 拍未发生复位（`inp.rst t = 0, inp.rst (t + 1) = 0`），
    则例化模块 `u := Module.instantiate "u_xp" axis_crosspoint inp` 在第 **`t + 2`** 拍输出的全部 4 个主端口
    （`tdata` 8-bit 字节通道、`tvalid`、`tlast`、`tuser`），
    严格等于第 **`t`** 拍输入选择信号 `inp.select t` 所指定的对应从端口在第 **`t`** 拍的输入值！ -/
theorem axis_crosspoint_mod_two_cycle_pipeline_spec (inp : CrosspointIn) (t : Nat)
    (h_rst0 : inp.rst t = 0)
    (h_rst1 : inp.rst (t + 1) = 0)
    (h_sel2 : (inp.select t).isTwoState = true)
    (h_d2   : (inp.s_axis_tdata t).isTwoState = true)
    (h_v2   : (inp.s_axis_tvalid t).isTwoState = true)
    (h_l2   : (inp.s_axis_tlast t).isTwoState = true)
    (h_u2   : (inp.s_axis_tuser t).isTwoState = true) :
    let u    := Module.instantiate "u_xp" (axis_crosspoint) inp
    let sel0 := (inp.select t)⟦1 : 0⟧
    let sel1 := (inp.select t)⟦3 : 2⟧
    let sel2 := (inp.select t)⟦5 : 4⟧
    let sel3 := (inp.select t)⟦7 : 6⟧
    let laneByte (bus : VVal .unsigned 32) (idx : VVal .unsigned 2) : VVal .unsigned 8 :=
      bus⟦(VVal.mulCtx idx (VVal.ofInt 32 .signed 8) 32) +: 8⟧
    (u.m_axis_tdata (t + 2))⟦7  : 0⟧  = laneByte (inp.s_axis_tdata t) sel0 ∧
    (u.m_axis_tdata (t + 2))⟦15 : 8⟧  = laneByte (inp.s_axis_tdata t) sel1 ∧
    (u.m_axis_tdata (t + 2))⟦23 : 16⟧ = laneByte (inp.s_axis_tdata t) sel2 ∧
    (u.m_axis_tdata (t + 2))⟦31 : 24⟧ = laneByte (inp.s_axis_tdata t) sel3 ∧
    (u.m_axis_tvalid (t + 2))⟦0⟧ = (inp.s_axis_tvalid t).bit sel0 ∧
    (u.m_axis_tvalid (t + 2))⟦1⟧ = (inp.s_axis_tvalid t).bit sel1 ∧
    (u.m_axis_tvalid (t + 2))⟦2⟧ = (inp.s_axis_tvalid t).bit sel2 ∧
    (u.m_axis_tvalid (t + 2))⟦3⟧ = (inp.s_axis_tvalid t).bit sel3 ∧
    (u.m_axis_tlast  (t + 2))⟦0⟧ = (inp.s_axis_tlast  t).bit sel0 ∧
    (u.m_axis_tlast  (t + 2))⟦1⟧ = (inp.s_axis_tlast  t).bit sel1 ∧
    (u.m_axis_tlast  (t + 2))⟦2⟧ = (inp.s_axis_tlast  t).bit sel2 ∧
    (u.m_axis_tlast  (t + 2))⟦3⟧ = (inp.s_axis_tlast  t).bit sel3 ∧
    (u.m_axis_tuser  (t + 2))⟦0⟧ = (inp.s_axis_tuser  t).bit sel0 ∧
    (u.m_axis_tuser  (t + 2))⟦1⟧ = (inp.s_axis_tuser  t).bit sel1 ∧
    (u.m_axis_tuser  (t + 2))⟦2⟧ = (inp.s_axis_tuser  t).bit sel2 ∧
    (u.m_axis_tuser  (t + 2))⟦3⟧ = (inp.s_axis_tuser  t).bit sel3 := by
  -- 分两阶段验证两拍流水线（`t → t + 1` Stage-1 输入打拍，`t + 1 → t + 2` Stage-2 4×4 动态 `+:` 交叉路由）：
  let regs := always_posedge (crosspointSeqNext inp) crosspointDeclInit
  -- 第 1 阶段（`t → t + 1`）：在 `inp.rst t = 0` 下，Stage-1 输入寄存器精确锁存第 `t` 拍从端口信号与 `select`
  have hs1_d   : (regs (t + 1)).s_axis_tdata_reg  = inp.s_axis_tdata t := rfl
  have hs1_l   : (regs (t + 1)).s_axis_tlast_reg  = inp.s_axis_tlast t := rfl
  have hs1_u   : (regs (t + 1)).s_axis_tuser_reg  = inp.s_axis_tuser t := rfl
  have hs1_v   : (regs (t + 1)).s_axis_tvalid_reg = inp.s_axis_tvalid t := by
    change ((inp.rst t) ?ᵥ (0 : VVal .unsigned 4) : (inp.s_axis_tvalid t)) = _
    rw [h_rst0]; generalize inp.s_axis_tvalid t = v; rcases v with ⟨⟨vv, vx⟩⟩; v05_decide
  have hs1_sel : (regs (t + 1)).select_reg = inp.select t := by
    change ((inp.rst t) ?ᵥ (0 : VVal .unsigned 8) : (inp.select t)) = _
    rw [h_rst0]; generalize inp.select t = s; rcases s with ⟨⟨sv, sx⟩⟩; v05_decide
  -- 第 2 阶段（`t + 1 → t + 2`）：展开第 `t + 2` 拍输出 `assign` 线网并代入第 1 阶段锁存值，由 `v05_decide` 一键验证全部 16 项通道切片断言
  dsimp only [Module.instantiate, axis_crosspoint, generateIf, assign]
  simp only [↓reduceIte, VVal.assignTo_self]
  change (let s2 := crosspointSeqNext inp (t + 1) (regs (t + 1))
          let sel0 := (inp.select t)⟦1 : 0⟧
          let sel1 := (inp.select t)⟦3 : 2⟧
          let sel2 := (inp.select t)⟦5 : 4⟧
          let sel3 := (inp.select t)⟦7 : 6⟧
          let laneByte (bus : VVal .unsigned 32) (idx : VVal .unsigned 2) : VVal .unsigned 8 :=
            bus⟦(VVal.mulCtx idx (VVal.ofInt 32 .signed 8) 32) +: 8⟧
          s2.m_axis_tdata_reg⟦7  : 0⟧  = laneByte (inp.s_axis_tdata t) sel0 ∧
          s2.m_axis_tdata_reg⟦15 : 8⟧  = laneByte (inp.s_axis_tdata t) sel1 ∧
          s2.m_axis_tdata_reg⟦23 : 16⟧ = laneByte (inp.s_axis_tdata t) sel2 ∧
          s2.m_axis_tdata_reg⟦31 : 24⟧ = laneByte (inp.s_axis_tdata t) sel3 ∧
          s2.m_axis_tvalid_reg⟦0⟧ = (inp.s_axis_tvalid t).bit sel0 ∧
          s2.m_axis_tvalid_reg⟦1⟧ = (inp.s_axis_tvalid t).bit sel1 ∧
          s2.m_axis_tvalid_reg⟦2⟧ = (inp.s_axis_tvalid t).bit sel2 ∧
          s2.m_axis_tvalid_reg⟦3⟧ = (inp.s_axis_tvalid t).bit sel3 ∧
          s2.m_axis_tlast_reg⟦0⟧  = (inp.s_axis_tlast  t).bit sel0 ∧
          s2.m_axis_tlast_reg⟦1⟧  = (inp.s_axis_tlast  t).bit sel1 ∧
          s2.m_axis_tlast_reg⟦2⟧  = (inp.s_axis_tlast  t).bit sel2 ∧
          s2.m_axis_tlast_reg⟦3⟧  = (inp.s_axis_tlast  t).bit sel3 ∧
          s2.m_axis_tuser_reg⟦0⟧  = (inp.s_axis_tuser  t).bit sel0 ∧
          s2.m_axis_tuser_reg⟦1⟧  = (inp.s_axis_tuser  t).bit sel1 ∧
          s2.m_axis_tuser_reg⟦2⟧  = (inp.s_axis_tuser  t).bit sel2 ∧
          s2.m_axis_tuser_reg⟦3⟧  = (inp.s_axis_tuser  t).bit sel3)
  dsimp only [crosspointSeqNext]
  rw [h_rst1, hs1_d, hs1_l, hs1_u, hs1_v, hs1_sel]
  generalize regs (t + 1) = s1
  revert h_sel2 h_d2 h_v2 h_l2 h_u2
  generalize inp.select t        = sel_t
  generalize inp.s_axis_tdata t  = d_t
  generalize inp.s_axis_tvalid t = v_t
  generalize inp.s_axis_tlast t  = l_t
  generalize inp.s_axis_tuser t  = u_t
  rcases s1 with ⟨_, _, _, _, _, _, _, ⟨⟨mdv, mdx⟩⟩, _, ⟨⟨mvv, mvx⟩⟩, ⟨⟨mlv, mlx⟩⟩, _, _, ⟨⟨muv, mux⟩⟩, _⟩
  rcases sel_t with ⟨⟨selv, selx⟩⟩
  rcases d_t   with ⟨⟨dv, dx⟩⟩
  rcases v_t   with ⟨⟨vv, vx⟩⟩
  rcases l_t   with ⟨⟨lv, lx⟩⟩
  rcases u_t   with ⟨⟨uv, ux⟩⟩
  intro h_sel2 h_d2 h_v2 h_l2 h_u2
  v05_decide

/-- 定理 2（与 `GoldenCases.AxisCrosspoint` 在无限时钟周期 `∀ t : Nat` 上的全轨迹严格等价）： -/
theorem axis_crosspoint_equiv_golden
    (s_in : Signal GoldenCases.AxisCrosspoint.CrosspointIn) :
    let inp : CrosspointIn :=
      { rst           := fun t => (s_in t).rst
        s_axis_tdata  := fun t => (s_in t).s_axis_tdata
        s_axis_tkeep  := fun t => (s_in t).s_axis_tkeep
        s_axis_tvalid := fun t => (s_in t).s_axis_tvalid
        s_axis_tlast  := fun t => (s_in t).s_axis_tlast
        s_axis_tid    := fun t => (s_in t).s_axis_tid
        s_axis_tdest  := fun t => (s_in t).s_axis_tdest
        s_axis_tuser  := fun t => (s_in t).s_axis_tuser
        select        := fun t => (s_in t).select }
    let u := (axis_crosspoint).inst inp
    let g := (GoldenCases.AxisCrosspoint.axis_crosspoint).run s_in
    ∀ t : Nat,
      u.m_axis_tdata t  = (g t).m_axis_tdata ∧
      u.m_axis_tkeep t  = (g t).m_axis_tkeep ∧
      u.m_axis_tvalid t = (g t).m_axis_tvalid ∧
      u.m_axis_tlast t  = (g t).m_axis_tlast ∧
      u.m_axis_tid t    = (g t).m_axis_tid ∧
      u.m_axis_tdest t  = (g t).m_axis_tdest ∧
      u.m_axis_tuser t  = (g t).m_axis_tuser := by
  intro inp u g
  have h_st : ∀ t : Nat,
      always_posedge (crosspointSeqNext inp) crosspointDeclInit t =
      (GoldenCases.AxisCrosspoint.axis_crosspoint).stateStream s_in t := by
    intro t
    induction t with
    | zero => rfl
    | succ k ih =>
      simp only [always_posedge_succ, VModule.stateStream_succ, VModule.step]
      rw [ih]
      rfl
  intro t
  have ht := h_st t
  dsimp only [u, g, axis_crosspoint, GoldenCases.AxisCrosspoint.axis_crosspoint,
              generateIf, VModule.run, VModule.out, Signal.const]
  simp only [↓reduceIte, assign, VVal.assignTo_self]
  rw [ht]
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

end ModuleCases.AxisCrosspoint
