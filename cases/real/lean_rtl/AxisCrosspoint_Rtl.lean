/-
  AxisCrosspoint_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/axis_crosspoint.v`：两级流水 `S × M` 参数化 AXI4-Stream 交叉路由矩阵。
-/
import AxisCrosspoint_Ports

open Verilog05

namespace AxisCrosspoint

structure CrosspointState (p : Params := {}) where
  s_axis_tdata_reg  : VVal .unsigned (p.S_COUNT * p.DATA_WIDTH)
  s_axis_tkeep_reg  : VVal .unsigned (p.S_COUNT * p.KEEP_WIDTH)
  s_axis_tvalid_reg : VVal .unsigned p.S_COUNT
  s_axis_tlast_reg  : VVal .unsigned p.S_COUNT
  s_axis_tid_reg    : VVal .unsigned (p.S_COUNT * p.ID_WIDTH)
  s_axis_tdest_reg  : VVal .unsigned (p.S_COUNT * p.DEST_WIDTH)
  s_axis_tuser_reg  : VVal .unsigned (p.S_COUNT * p.USER_WIDTH)
  m_axis_tdata_reg  : VVal .unsigned (p.M_COUNT * p.DATA_WIDTH)
  m_axis_tkeep_reg  : VVal .unsigned (p.M_COUNT * p.KEEP_WIDTH)
  m_axis_tvalid_reg : VVal .unsigned p.M_COUNT
  m_axis_tlast_reg  : VVal .unsigned p.M_COUNT
  m_axis_tid_reg    : VVal .unsigned (p.M_COUNT * p.ID_WIDTH)
  m_axis_tdest_reg  : VVal .unsigned (p.M_COUNT * p.DEST_WIDTH)
  m_axis_tuser_reg  : VVal .unsigned (p.M_COUNT * p.USER_WIDTH)
  select_reg        : VVal .unsigned (p.M_COUNT * p.CL_S_COUNT)
  deriving DecidableEq, Repr

instance {p : Params} : HasInitX (CrosspointState p) where
  initX :=
    { s_axis_tdata_reg  := HasInitX.initX, s_axis_tkeep_reg  := HasInitX.initX,
      s_axis_tvalid_reg := HasInitX.initX, s_axis_tlast_reg  := HasInitX.initX,
      s_axis_tid_reg    := HasInitX.initX, s_axis_tdest_reg  := HasInitX.initX,
      s_axis_tuser_reg  := HasInitX.initX,
      m_axis_tdata_reg  := HasInitX.initX, m_axis_tkeep_reg  := HasInitX.initX,
      m_axis_tvalid_reg := HasInitX.initX, m_axis_tlast_reg  := HasInitX.initX,
      m_axis_tid_reg    := HasInitX.initX, m_axis_tdest_reg  := HasInitX.initX,
      m_axis_tuser_reg  := HasInitX.initX, select_reg        := HasInitX.initX }

@[simp] def crosspointDeclInit (p : Params) : CrosspointState p :=
  { s_axis_tdata_reg  := 0, s_axis_tkeep_reg  := 0, s_axis_tvalid_reg := 0,
    s_axis_tlast_reg  := 0, s_axis_tid_reg    := 0, s_axis_tdest_reg  := 0,
    s_axis_tuser_reg  := 0,
    m_axis_tdata_reg  := 0, m_axis_tkeep_reg  := 0, m_axis_tvalid_reg := 0,
    m_axis_tlast_reg  := 0, m_axis_tid_reg    := 0, m_axis_tdest_reg  := 0,
    m_axis_tuser_reg  := 0, select_reg        := 0 }

@[simp] def crosspointSeqNext (p : Params) (inp : InputPorts p) (t : Nat)
    (s : CrosspointState p) : CrosspointState p :=
  let DATA_W : integer := VVal.ofInt 32 .signed (Int.ofNat p.DATA_WIDTH)
  let KEEP_W : integer := VVal.ofInt 32 .signed (Int.ofNat p.KEEP_WIDTH)
  let ID_W   : integer := VVal.ofInt 32 .signed (Int.ofNat p.ID_WIDTH)
  let DEST_W : integer := VVal.ofInt 32 .signed (Int.ofNat p.DEST_WIDTH)
  let USER_W : integer := VVal.ofInt 32 .signed (Int.ofNat p.USER_WIDTH)
  let CL_S   : integer := VVal.ofInt 32 .signed (Int.ofNat p.CL_S_COUNT)
  let routed :=
    vfor p.M_COUNT
      ( s.m_axis_tdata_reg, s.m_axis_tkeep_reg, s.m_axis_tvalid_reg,
        s.m_axis_tlast_reg, s.m_axis_tid_reg,   s.m_axis_tdest_reg, s.m_axis_tuser_reg )
      fun (i : integer) (acc_d, acc_k, acc_v, acc_l, acc_id, acc_dst, acc_u) =>
        let sel_base : integer := i * CL_S
        let sel_i    : VVal .unsigned p.CL_S_COUNT := s.select_reg⟦sel_base +: p.CL_S_COUNT⟧
        let src_d_off   : VVal .unsigned 32 := VVal.mulCtx sel_i DATA_W 32
        let src_k_off   : VVal .unsigned 32 := VVal.mulCtx sel_i KEEP_W 32
        let src_id_off  : VVal .unsigned 32 := VVal.mulCtx sel_i ID_W   32
        let src_dst_off : VVal .unsigned 32 := VVal.mulCtx sel_i DEST_W 32
        let src_u_off   : VVal .unsigned 32 := VVal.mulCtx sel_i USER_W 32
        ( VVal.updatePlusSlice p.DATA_WIDTH acc_d   (i * DATA_W) (s.s_axis_tdata_reg⟦src_d_off +: p.DATA_WIDTH⟧),
          VVal.updatePlusSlice p.KEEP_WIDTH acc_k   (i * KEEP_W) (s.s_axis_tkeep_reg⟦src_k_off +: p.KEEP_WIDTH⟧),
          VVal.updatePlusSlice 1            acc_v   i            (s.s_axis_tvalid_reg.bit sel_i),
          VVal.updatePlusSlice 1            acc_l   i            (s.s_axis_tlast_reg.bit  sel_i),
          VVal.updatePlusSlice p.ID_WIDTH   acc_id  (i * ID_W)   (s.s_axis_tid_reg⟦src_id_off +: p.ID_WIDTH⟧),
          VVal.updatePlusSlice p.DEST_WIDTH acc_dst (i * DEST_W) (s.s_axis_tdest_reg⟦src_dst_off +: p.DEST_WIDTH⟧),
          VVal.updatePlusSlice p.USER_WIDTH acc_u   (i * USER_W) (s.s_axis_tuser_reg⟦src_u_off +: p.USER_WIDTH⟧) )
  let (m_d, m_k, m_v, m_l, m_id, m_dst, m_u) := routed
  { s_axis_tdata_reg  := inp.s_axis_tdata t
    s_axis_tkeep_reg  := inp.s_axis_tkeep t
    s_axis_tvalid_reg := (inp.rst t) ?ᵥ (0 : VVal .unsigned p.S_COUNT) : (inp.s_axis_tvalid t)
    s_axis_tlast_reg  := inp.s_axis_tlast t
    s_axis_tid_reg    := inp.s_axis_tid t
    s_axis_tdest_reg  := inp.s_axis_tdest t
    s_axis_tuser_reg  := inp.s_axis_tuser t
    m_axis_tdata_reg  := m_d
    m_axis_tkeep_reg  := m_k
    m_axis_tvalid_reg := (inp.rst t) ?ᵥ (0 : VVal .unsigned p.M_COUNT) : m_v
    m_axis_tlast_reg  := m_l
    m_axis_tid_reg    := m_id
    m_axis_tdest_reg  := m_dst
    m_axis_tuser_reg  := m_u
    select_reg        := (inp.rst t) ?ᵥ (0 : VVal .unsigned (p.M_COUNT * p.CL_S_COUNT)) : (inp.select t) }

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let seq_regs : Signal (CrosspointState p) :=
      always_posedge (crosspointSeqNext p inp) (crosspointDeclInit p)

    let m_axis_tdata_reg  : reg (p.M_COUNT * p.DATA_WIDTH) := fun t => (seq_regs t).m_axis_tdata_reg
    let m_axis_tkeep_reg  : reg (p.M_COUNT * p.KEEP_WIDTH) := fun t => (seq_regs t).m_axis_tkeep_reg
    let m_axis_tvalid_reg : reg p.M_COUNT                  := fun t => (seq_regs t).m_axis_tvalid_reg
    let m_axis_tlast_reg  : reg p.M_COUNT                  := fun t => (seq_regs t).m_axis_tlast_reg
    let m_axis_tid_reg    : reg (p.M_COUNT * p.ID_WIDTH)   := fun t => (seq_regs t).m_axis_tid_reg
    let m_axis_tdest_reg  : reg (p.M_COUNT * p.DEST_WIDTH) := fun t => (seq_regs t).m_axis_tdest_reg
    let m_axis_tuser_reg  : reg (p.M_COUNT * p.USER_WIDTH) := fun t => (seq_regs t).m_axis_tuser_reg

    let tie_ones_keep : wire (p.M_COUNT * p.KEEP_WIDTH) := Signal.const (VVal.allOnes (p.M_COUNT * p.KEEP_WIDTH) .unsigned)
    let tie_ones_last : wire p.M_COUNT                  := Signal.const (VVal.allOnes p.M_COUNT .unsigned)
    let tie_zero_id   : wire (p.M_COUNT * p.ID_WIDTH)   := Signal.const 0
    let tie_zero_dest : wire (p.M_COUNT * p.DEST_WIDTH) := Signal.const 0
    let tie_zero_user : wire (p.M_COUNT * p.USER_WIDTH) := Signal.const 0

    let m_axis_tdata  : wire (p.M_COUNT * p.DATA_WIDTH) := assign m_axis_tdata_reg
    let m_axis_tkeep  : wire (p.M_COUNT * p.KEEP_WIDTH) := generateIf p.KEEP_ENABLE (assign m_axis_tkeep_reg) tie_ones_keep
    let m_axis_tvalid : wire p.M_COUNT                  := assign m_axis_tvalid_reg
    let m_axis_tlast  : wire p.M_COUNT                  := generateIf p.LAST_ENABLE (assign m_axis_tlast_reg) tie_ones_last
    let m_axis_tid    : wire (p.M_COUNT * p.ID_WIDTH)   := generateIf p.ID_ENABLE   (assign m_axis_tid_reg)   tie_zero_id
    let m_axis_tdest  : wire (p.M_COUNT * p.DEST_WIDTH) := generateIf p.DEST_ENABLE (assign m_axis_tdest_reg) tie_zero_dest
    let m_axis_tuser  : wire (p.M_COUNT * p.USER_WIDTH) := generateIf p.USER_ENABLE (assign m_axis_tuser_reg) tie_zero_user
    { m_axis_tdata, m_axis_tkeep, m_axis_tvalid, m_axis_tlast, m_axis_tid, m_axis_tdest, m_axis_tuser }

end AxisCrosspoint
