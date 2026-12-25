/-
  ServAligner_Proof
  [Step 4: 翻译器稳态生成锁定定理签名 -> 闭合证明]
-/
import ServAligner_Rtl
import ServAligner_Spec

open Verilog05

namespace ServAligner

/-- 必考题 1（非空真见证）。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  exact ⟨{
    rst := Signal.const 0
    i_ibus_adr := Signal.const 0
    i_ibus_cyc := Signal.const 0
    i_wb_ibus_rdt := Signal.const 0
    i_wb_ibus_ack := Signal.const 0
  }, trivial⟩
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）。 -/
theorem satisfies_spec (p : Params) (_hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  intro inp _
  constructor
  · intro t h_rst h_ack2 h_alig
    simp only [rtl, assign, Signal.band_apply, always_posedge_succ, h_rst]
    generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1)  = cm_t
    generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 16) = lh_t
    revert h_alig h_ack2
    generalize inp.i_ibus_adr    (t + 1) = adr1
    generalize inp.i_wb_ibus_rdt (t + 1) = rdt1
    generalize inp.i_wb_ibus_ack (t + 1) = ack1
    rcases cm_t with ⟨⟨cmv, cmx⟩⟩
    rcases lh_t with ⟨⟨lhv, lhx⟩⟩
    rcases adr1 with ⟨⟨av, ax⟩⟩
    rcases rdt1 with ⟨⟨rv, rx⟩⟩
    rcases ack1 with ⟨⟨kv, kx⟩⟩
    intro h_alig h_ack2
    v05_decide
  · intro t pc w_lo w_hi h_mis h_rst0 h_rst1 h_adr1 h_rdt1 h_ack1 h_adr2 h_rdt2 h_ack2
    simp only [rtl, assign, Signal.band_apply, always_posedge_succ,
               h_rst0, h_rst1, h_adr1, h_rdt1, h_ack1, h_adr2, h_rdt2, h_ack2]
    generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1)  = cm_t
    generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 16) = lh_t
    generalize inp.i_wb_ibus_ack t = ack0
    generalize inp.i_wb_ibus_rdt t = rdt0
    revert h_mis
    rcases pc   with ⟨⟨pcv, pcx⟩⟩
    rcases w_lo with ⟨⟨wlv, wlx⟩⟩
    rcases w_hi with ⟨⟨whv, whx⟩⟩
    rcases cm_t with ⟨⟨cmv, cmx⟩⟩
    rcases lh_t with ⟨⟨lhv, lhx⟩⟩
    rcases ack0 with ⟨⟨a0v, a0x⟩⟩
    rcases rdt0 with ⟨⟨r0v, r0x⟩⟩
    intro h_mis
    v05_decide
  -- [PROOF_END]

end ServAligner
