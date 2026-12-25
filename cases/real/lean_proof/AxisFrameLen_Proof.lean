/-
  AxisFrameLen_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import AxisFrameLen_Rtl
import AxisFrameLen_Spec

open Verilog05

namespace AxisFrameLen

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{
    rst := Signal.const 0
    monitor_axis_tkeep := Signal.const 0
    monitor_axis_tvalid := Signal.const 0
    monitor_axis_tready := Signal.const 0
    monitor_axis_tlast := Signal.const 0
  }, trivial⟩
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  dsimp [valid_params] at hp
  subst hp
  intro inp _ t h_r0 h_r1 h_v1 h_y1 h_k1 h_l1 h_r2 h_v2 h_y2 h_k2 h_l2 h_r3 h_v3
  simp only [rtl, assign, always_posedge_succ,
             h_r0, h_r1, h_v1, h_y1, h_k1, h_l1, h_r2, h_v2, h_y2, h_k2, h_l2, h_r3, h_v3]
  generalize (always_posedge _ (0, 0) t : VVal .unsigned 16 × VVal .unsigned 1) = st_t
  generalize inp.monitor_axis_tready t       = rdy0
  generalize inp.monitor_axis_tvalid t       = val0
  generalize inp.monitor_axis_tlast  t       = lst0
  generalize inp.monitor_axis_tkeep  t       = kp0
  generalize inp.monitor_axis_tready (t + 3) = rdy3
  generalize inp.monitor_axis_tlast  (t + 3) = lst3
  generalize inp.monitor_axis_tkeep  (t + 3) = kp3
  rcases st_t with ⟨⟨⟨flv, flx⟩⟩, ⟨⟨fvv, fvx⟩⟩⟩
  rcases rdy3 with ⟨⟨r3v, r3x⟩⟩
  v05_decide
  -- [PROOF_END]

end AxisFrameLen
