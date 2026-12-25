/-
  FatalVecAdd_Proof
  [Step 4A: 负面测试现场 —— 当 RTL (`a - b`) 与 SPEC (`a + b`) 对不上时，稳态证明模板会发生什么？]

  运行 `lake build FatalProof`（或在编辑器中打开本文件）可见：
  1. `env_realizable` 正常通过（说明 SPEC 的输入前提本身没有任何问题）；
  2. `satisfies_spec` 被 Lean 4 内核与 `v05_decide`（底层 `bv_decide`）**当场拦截拒绝**，
     并自动抓出导致 `a - b ≠ a + b` 的**具体反例输入赋值（Counterexample）**！
  3. 由于 `_Ports`、`_Rtl`、`_Spec` 及下方定理签名均只读锁定，任何证明 Agent 都无法通过“改弱规格”蒙混过关，
     只能上报 Bug 并生成旁边的形式化证伪报告 `FatalVecAdd_Disproof.lean`。
-/
import FatalVecAdd_Rtl
import FatalVecAdd_Spec

open Verilog05

namespace FatalVecAdd

/-- 必考题 1（非空真见证）：正常通过，确认 SPEC 输入前提合法。 -/
theorem env_realizable (p : Params) (_hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  refine ⟨{ rst := Signal.const 0, a := Signal.const 0, b := Signal.const 0 }, ?_⟩
  intro t
  simp [Signal.const, VVal.isTwoState, FourVec.isTwoState]
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）：因 RTL 误写为减法 `a - b`，此处将被 `v05_decide` 精准报错并直接打印硬件反例向量！ -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  cases p with
  | mk W =>
    dsimp [valid_params] at hp
    subst hp
    intro inp h_env
    rcases inp with ⟨rst, a, b⟩
    change wire 1 at rst
    change wire 8 at a b
    dsimp only [assume_env] at h_env
    dsimp only [spec, rtl]
    intro t
    have ⟨hr2, ha2, hb2⟩ := h_env t
    simp only [always_posedge_succ]
    constructor
    · intro hr1
      rw [hr1]
      v05_decide
    · intro hr0
      rw [hr0]
      clear hr0 hr2 h_env
      revert ha2 hb2
      generalize a t = at_v
      generalize b t = bt_v
      rcases at_v with ⟨⟨av, ax⟩⟩
      rcases bt_v with ⟨⟨bv, bx⟩⟩
      intro ha2 hb2
      -- `v05_decide` 自动剥离四态与时序外壳化简至 `av - bv = av + bv` 后拒绝放行，由 `bv_decide` 直接打印具体反例赋值：
      try v05_decide
      bv_decide
  -- [PROOF_END]

end FatalVecAdd
