/-
  AxisCrosspoint_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import AxisCrosspoint_Rtl
import AxisCrosspoint_Spec

open Verilog05

namespace AxisCrosspoint

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{
    rst := Signal.const 0, s_axis_tdata := Signal.const 0, s_axis_tkeep := Signal.const 0,
    s_axis_tvalid := Signal.const 0, s_axis_tlast := Signal.const 0, s_axis_tid := Signal.const 0,
    s_axis_tdest := Signal.const 0, s_axis_tuser := Signal.const 0, select := Signal.const 0
  }, trivial⟩
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  dsimp [valid_params] at hp
  subst hp
  intro inp _
  rcases inp with ⟨rst, s_tdata, s_tkeep, s_tvalid, s_tlast, s_tid, s_tdest, s_tuser, sel⟩
  change wire 1  at rst
  change wire 32 at s_tdata s_tid s_tdest
  change wire 4  at s_tkeep s_tvalid s_tlast s_tuser
  change wire 8  at sel
  let inp0 : InputPorts {} := ⟨rst, s_tdata, s_tkeep, s_tvalid, s_tlast, s_tid, s_tdest, s_tuser, sel⟩
  dsimp only [spec]
  intro t h_rst0 h_rst1 h_sel2 h_d2 h_v2 h_l2 h_u2 m hm
  let regs := always_posedge (crosspointSeqNext {} inp0) (crosspointDeclInit {})
  have hs1_d   : (regs (t + 1)).s_axis_tdata_reg  = s_tdata t := rfl
  have hs1_l   : (regs (t + 1)).s_axis_tlast_reg  = s_tlast t := rfl
  have hs1_u   : (regs (t + 1)).s_axis_tuser_reg  = s_tuser t := rfl
  have hs1_v   : (regs (t + 1)).s_axis_tvalid_reg = s_tvalid t := by
    change ((rst t) ?ᵥ (0 : VVal .unsigned 4) : (s_tvalid t)) = _
    rw [h_rst0]; generalize s_tvalid t = v; rcases v with ⟨⟨vv, vx⟩⟩; v05_decide
  have hs1_sel : (regs (t + 1)).select_reg = sel t := by
    change ((rst t) ?ᵥ (0 : VVal .unsigned 8) : (sel t)) = _
    rw [h_rst0]; generalize sel t = s; rcases s with ⟨⟨sv, sx⟩⟩; v05_decide
  have hm4 : m = 0 ∨ m = 1 ∨ m = 2 ∨ m = 3 := by
    change m < 4 at hm
    omega
  dsimp only [rtl, generateIf, assign, Params.CL_S_COUNT]
  simp only [↓reduceIte, VVal.assignTo_self]
  change (let s2 := crosspointSeqNext {} inp0 (t + 1) (regs (t + 1))
          let sel_m : VVal .unsigned 2 := VVal.slice (m * 2) 2 (sel t)
          let src_d_off : VVal .unsigned 32 := VVal.mulCtx sel_m (VVal.ofInt 32 .signed 8) 32
          let src_u_off : VVal .unsigned 32 := VVal.mulCtx sel_m (VVal.ofInt 32 .signed 1) 32
          VVal.slice (m * 8) 8 s2.m_axis_tdata_reg = (s_tdata t)⟦src_d_off +: 8⟧ ∧
          s2.m_axis_tvalid_reg⟦m⟧ = (s_tvalid t).bit sel_m ∧
          s2.m_axis_tlast_reg⟦m⟧  = (s_tlast  t).bit sel_m ∧
          VVal.slice (m * 1) 1 s2.m_axis_tuser_reg = (s_tuser t)⟦src_u_off +: 1⟧)
  dsimp only [inp0, crosspointSeqNext, Params.CL_S_COUNT]
  rw [h_rst1, hs1_d, hs1_l, hs1_u, hs1_v, hs1_sel]
  generalize regs (t + 1) = s1
  rcases s1 with ⟨_, _, _, _, _, _, _, md, _, mv, ml, _, _, mu, _⟩
  change VVal .unsigned 32 at md
  change VVal .unsigned 4  at mv ml mu
  revert h_sel2 h_d2 h_v2 h_l2 h_u2
  generalize sel t      = sel_t
  generalize s_tdata t  = d_t
  generalize s_tvalid t = v_t
  generalize s_tlast t  = l_t
  generalize s_tuser t  = u_t
  rcases md    with ⟨⟨mdv, mdx⟩⟩
  rcases mv    with ⟨⟨mvv, mvx⟩⟩
  rcases ml    with ⟨⟨mlv, mlx⟩⟩
  rcases mu    with ⟨⟨muv, mux⟩⟩
  rcases sel_t with ⟨⟨selv, selx⟩⟩
  rcases d_t   with ⟨⟨dv, dx⟩⟩
  rcases v_t   with ⟨⟨vv, vx⟩⟩
  rcases l_t   with ⟨⟨lv, lx⟩⟩
  rcases u_t   with ⟨⟨uv, ux⟩⟩
  intro h_sel2 h_d2 h_v2 h_l2 h_u2
  rcases hm4 with rfl | rfl | rfl | rfl <;> v05_decide
  -- [PROOF_END]

end AxisCrosspoint
