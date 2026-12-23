/-
  GoldenCases.AxisCrosspoint
  第 0 阶段黄金测例 9：对照开源模块 `cases/verilog/axis_crosspoint.v`（Alex Forencich `verilog-axis`，MIT）。
  核心语义覆盖：
  - 扁平化多端口总线打包（`S_COUNT = 4 × M_COUNT = 4, DATA_WIDTH = 8, CL_S_COUNT = $clog2(4) = 2`）；
  - 时序块内有界静态 `for (i = 0; i < M_COUNT; i = i + 1)` 循环（`i : integer`）；
  - 嵌套左右端动态变量索引升序部分选择 `m_axis_tdata_reg[i*DATA_WIDTH +: DATA_WIDTH] <= s_axis_tdata_reg[select_reg[i*CL_S_COUNT +: CL_S_COUNT]*DATA_WIDTH +: DATA_WIDTH]`；
  - 参数门控边带常量绑死（`KEEP_ENABLE = 0 ↦ 全 1`, `ID_ENABLE = 0 ↦ 全 0`, `DEST_ENABLE = 0 ↦ 全 0`）；
  - 形式化验证定理：
    1. 复位清零有效性（`m_axis_tvalid = 0`）与禁用边带恒定绑死不变式；
    2. 完整 4×4 两级流水线交叉开关路由等价定理：对任意 4 路输入数据/控制流与任意 4 路 2-bit 路由选择字 `select`，
       经过 2 拍流水线后，全部 4 个输出主端口 `m ∈ {0,1,2,3}` 的 `tdata`、`tvalid`、`tlast`、`tuser`
       均 100% 精确等于 `select[m]` 所指定的源从端口在第 0 拍的输入切片！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.AxisCrosspoint

/-! ### 1. 默认 4×4（`DATA_WIDTH = 8`）端口与两级流水寄存器状态结构体 -/

structure CrosspointIn where
  rst           : VVal .unsigned 1
  s_axis_tdata  : VVal .unsigned 32 -- 4 * 8
  s_axis_tkeep  : VVal .unsigned 4  -- 4 * 1
  s_axis_tvalid : VVal .unsigned 4
  s_axis_tlast  : VVal .unsigned 4
  s_axis_tid    : VVal .unsigned 32 -- 4 * 8
  s_axis_tdest  : VVal .unsigned 32 -- 4 * 8
  s_axis_tuser  : VVal .unsigned 4  -- 4 * 1
  select        : VVal .unsigned 8  -- 4 * $clog2(4) = 4 * 2

structure CrosspointState where
  -- Stage-1 input pipeline registers
  s_axis_tdata_reg  : VVal .unsigned 32
  s_axis_tkeep_reg  : VVal .unsigned 4
  s_axis_tvalid_reg : VVal .unsigned 4
  s_axis_tlast_reg  : VVal .unsigned 4
  s_axis_tid_reg    : VVal .unsigned 32
  s_axis_tdest_reg  : VVal .unsigned 32
  s_axis_tuser_reg  : VVal .unsigned 4
  -- Stage-2 routed output pipeline registers
  m_axis_tdata_reg  : VVal .unsigned 32
  m_axis_tkeep_reg  : VVal .unsigned 4
  m_axis_tvalid_reg : VVal .unsigned 4
  m_axis_tlast_reg  : VVal .unsigned 4
  m_axis_tid_reg    : VVal .unsigned 32
  m_axis_tdest_reg  : VVal .unsigned 32
  m_axis_tuser_reg  : VVal .unsigned 4
  -- Registered route selector
  select_reg        : VVal .unsigned 8
  deriving DecidableEq, Repr

structure CrosspointOut where
  m_axis_tdata  : VVal .unsigned 32
  m_axis_tkeep  : VVal .unsigned 4
  m_axis_tvalid : VVal .unsigned 4
  m_axis_tlast  : VVal .unsigned 4
  m_axis_tid    : VVal .unsigned 32
  m_axis_tdest  : VVal .unsigned 32
  m_axis_tuser  : VVal .unsigned 4
  deriving DecidableEq, Repr

/-! ### 2. `axis_crosspoint` 4×4 两级流水路由矩阵高可读 RTL 对译 -/

def axis_crosspoint
    (KEEP_ENABLE : parameter Bool := false)
    (LAST_ENABLE : parameter Bool := true)
    (ID_ENABLE   : parameter Bool := false)
    (DEST_ENABLE : parameter Bool := false)
    (USER_ENABLE : parameter Bool := true) :
    VModule CrosspointIn CrosspointState CrosspointOut :=
  let DATA_W : integer := VVal.ofInt 32 .signed 8
  let CL_S   : integer := VVal.ofInt 32 .signed 2
  { init :=
      { s_axis_tdata_reg  := 0, s_axis_tkeep_reg  := 0, s_axis_tvalid_reg := 0,
        s_axis_tlast_reg  := 0, s_axis_tid_reg    := 0, s_axis_tdest_reg  := 0,
        s_axis_tuser_reg  := 0,
        m_axis_tdata_reg  := 0, m_axis_tkeep_reg  := 0, m_axis_tvalid_reg := 0,
        m_axis_tlast_reg  := 0, m_axis_tid_reg    := 0, m_axis_tdest_reg  := 0,
        m_axis_tuser_reg  := 0,
        select_reg        := 0 }
    eval := fun s inp =>
      -- 对照: for (i = 0; i < M_COUNT; i = i + 1) begin ... end
      -- 注意遵循 IEEE 1364-2005 第 5.4 节：2-bit `sel_i` 与 32-bit `DATA_WIDTH (8)` 相乘在 32-bit 上下文中求值！
      let routed :=
        vfor 4
          ( s.m_axis_tdata_reg, s.m_axis_tkeep_reg, s.m_axis_tvalid_reg,
            s.m_axis_tlast_reg, s.m_axis_tid_reg,   s.m_axis_tdest_reg, s.m_axis_tuser_reg )
          fun (i : integer) (acc_d, acc_k, acc_v, acc_l, acc_id, acc_dst, acc_u) =>
            let sel_base : integer := i * CL_S
            let sel_i    : VVal .unsigned 2 := s.select_reg⟦sel_base +: 2⟧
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

      -- 对照: if (rst) begin s_axis_tvalid_reg <= 0; m_axis_tvalid_reg <= 0; select_reg <= 0; end
      let s' : CrosspointState :=
        { s_axis_tdata_reg  := inp.s_axis_tdata
          s_axis_tkeep_reg  := inp.s_axis_tkeep
          s_axis_tvalid_reg := inp.rst ?ᵥ (0 : VVal .unsigned 4) : inp.s_axis_tvalid
          s_axis_tlast_reg  := inp.s_axis_tlast
          s_axis_tid_reg    := inp.s_axis_tid
          s_axis_tdest_reg  := inp.s_axis_tdest
          s_axis_tuser_reg  := inp.s_axis_tuser
          m_axis_tdata_reg  := m_d
          m_axis_tkeep_reg  := m_k
          m_axis_tvalid_reg := inp.rst ?ᵥ (0 : VVal .unsigned 4) : m_v
          m_axis_tlast_reg  := m_l
          m_axis_tid_reg    := m_id
          m_axis_tdest_reg  := m_dst
          m_axis_tuser_reg  := m_u
          select_reg        := inp.rst ?ᵥ (0 : VVal .unsigned 8) : inp.select }

      let out : CrosspointOut :=
        { m_axis_tdata  := s.m_axis_tdata_reg
          m_axis_tkeep  := generateIf KEEP_ENABLE s.m_axis_tkeep_reg (VVal.allOnes 4 .unsigned)
          m_axis_tvalid := s.m_axis_tvalid_reg
          m_axis_tlast  := generateIf LAST_ENABLE s.m_axis_tlast_reg (VVal.allOnes 4 .unsigned)
          m_axis_tid    := generateIf ID_ENABLE   s.m_axis_tid_reg   0
          m_axis_tdest  := generateIf DEST_ENABLE s.m_axis_tdest_reg 0
          m_axis_tuser  := generateIf USER_ENABLE s.m_axis_tuser_reg 0 }
      (s', out) }

/-! ### 3. 形式化功能规格证明（零 `sorry`） -/

/-- 规格定理 1（同步复位有效性清零与禁用边带常量绑死不变式）：
    1. 在默认参数下，`m_axis_tkeep = 4'b1111`、`m_axis_tid = 0`、`m_axis_tdest = 0` 恒成立；
    2. 当 `inp.rst = 1` 时，下一拍两级流水线的有效位 `s_axis_tvalid_reg`、`m_axis_tvalid_reg` 与 `select_reg` 均被清零！ -/
theorem axis_crosspoint_reset_and_tieoff_spec (s : CrosspointState) (inp : CrosspointIn)
    (h_rst : inp.rst = 1) :
    let (s', out) := (axis_crosspoint).eval s inp
    out.m_axis_tkeep = 0b1111 ∧
    out.m_axis_tid = 0 ∧
    out.m_axis_tdest = 0 ∧
    s'.s_axis_tvalid_reg = 0 ∧
    s'.m_axis_tvalid_reg = 0 ∧
    s'.select_reg = 0 := by
  rcases s with ⟨sd, sk, sv, sl, sid, sdst, su, md, mk, mv, ml, mid, mdst, mu, ssel⟩
  rcases inp with ⟨rst, id, ik, iv, il, iid, idst, iu, isel⟩
  subst h_rst
  v05_decide [axis_crosspoint]

/-- 规格定理 2（4×4 两级流水线交叉开关全通道精确路由定理）：
    对任意初始状态 `s0`、任意第 0 拍四通道输入帧 `inp0`（`rst = 0` 且二值有效选择字 `sel`）与任意第 1 拍输入 `inp1`（`rst = 0`）：
    经历 Stage 1（`s1`）与 Stage 2（`s2`）两拍流水推进后，输出 `out2 := (axis_crosspoint).out s2 dummy`
    在全部 4 个输出主端口 `m ∈ {0, 1, 2, 3}` 上的 8-bit 数据字节、`tvalid`、`tlast` 与 `tuser`，
    均严格等于第 0 拍 `inp0.select` 为该主端口指定的输入从通道切片！ -/
theorem axis_crosspoint_two_stage_full_routing_spec
    (s0 : CrosspointState)
    (inp0 inp1 inp2 : CrosspointIn)
    (h_rst0 : inp0.rst = 0)
    (h_rst1 : inp1.rst = 0)
    (h_sel2 : inp0.select.isTwoState = true)
    (h_d2   : inp0.s_axis_tdata.isTwoState = true)
    (h_v2   : inp0.s_axis_tvalid.isTwoState = true)
    (h_l2   : inp0.s_axis_tlast.isTwoState = true)
    (h_u2   : inp0.s_axis_tuser.isTwoState = true) :
    let s1   := (axis_crosspoint).step s0 inp0
    let s2   := (axis_crosspoint).step s1 inp1
    let out2 := (axis_crosspoint).out  s2 inp2
    let sel0 := inp0.select⟦1 : 0⟧
    let sel1 := inp0.select⟦3 : 2⟧
    let sel2 := inp0.select⟦5 : 4⟧
    let sel3 := inp0.select⟦7 : 6⟧
    let laneByte (bus : VVal .unsigned 32) (idx : VVal .unsigned 2) : VVal .unsigned 8 :=
      bus⟦(VVal.mulCtx idx (VVal.ofInt 32 .signed 8) 32) +: 8⟧
    out2.m_axis_tdata⟦7  : 0⟧  = laneByte inp0.s_axis_tdata sel0 ∧
    out2.m_axis_tdata⟦15 : 8⟧  = laneByte inp0.s_axis_tdata sel1 ∧
    out2.m_axis_tdata⟦23 : 16⟧ = laneByte inp0.s_axis_tdata sel2 ∧
    out2.m_axis_tdata⟦31 : 24⟧ = laneByte inp0.s_axis_tdata sel3 ∧
    out2.m_axis_tvalid⟦0⟧ = inp0.s_axis_tvalid.bit sel0 ∧
    out2.m_axis_tvalid⟦1⟧ = inp0.s_axis_tvalid.bit sel1 ∧
    out2.m_axis_tvalid⟦2⟧ = inp0.s_axis_tvalid.bit sel2 ∧
    out2.m_axis_tvalid⟦3⟧ = inp0.s_axis_tvalid.bit sel3 ∧
    out2.m_axis_tlast⟦0⟧  = inp0.s_axis_tlast.bit  sel0 ∧
    out2.m_axis_tlast⟦1⟧  = inp0.s_axis_tlast.bit  sel1 ∧
    out2.m_axis_tlast⟦2⟧  = inp0.s_axis_tlast.bit  sel2 ∧
    out2.m_axis_tlast⟦3⟧  = inp0.s_axis_tlast.bit  sel3 ∧
    out2.m_axis_tuser⟦0⟧  = inp0.s_axis_tuser.bit  sel0 ∧
    out2.m_axis_tuser⟦1⟧  = inp0.s_axis_tuser.bit  sel1 ∧
    out2.m_axis_tuser⟦2⟧  = inp0.s_axis_tuser.bit  sel2 ∧
    out2.m_axis_tuser⟦3⟧  = inp0.s_axis_tuser.bit  sel3 := by
  rcases s0 with ⟨sd, sk, sv, sl, sid, sdst, su, md, mk, mv, ml, mid, mdst, mu, ssel⟩
  revert h_rst0 h_sel2 h_d2 h_v2 h_l2 h_u2
  rcases inp0 with ⟨r0, ⟨⟨idv, idx⟩⟩, ik0, ⟨⟨ivv, ivx⟩⟩, ⟨⟨ilv, ilx⟩⟩, iid0, idst0, ⟨⟨iuv, iux⟩⟩, ⟨⟨selv, selx⟩⟩⟩
  revert h_rst1
  rcases inp1 with ⟨r1, id1, ik1, iv1, il1, iid1, idst1, iu1, isel1⟩
  intro h_rst1 h_rst0 h_sel2 h_d2 h_v2 h_l2 h_u2
  subst h_rst0; subst h_rst1
  v05_decide [axis_crosspoint]

end GoldenCases.AxisCrosspoint
