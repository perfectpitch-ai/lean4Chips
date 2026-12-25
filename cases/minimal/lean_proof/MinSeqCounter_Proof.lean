/-
  MinSeqCounter_Proof
  [Step 4: 翻译器稳态生成的锁定定理签名与默认自动策略外壳]
  注意：
  - 定理签名 `env_realizable` 与 `satisfies_spec` 已由翻译器锁定，严禁修改签名行；
  - 协同证明智能体仅允许在局部辅助引理区添加 `private` 引理，并修改 `[PROOF_START .. PROOF_END]` 之间的证明体。
-/
import MinSeqCounter_Rtl
import MinSeqCounter_Spec

open Verilog05

namespace MinSeqCounter

/-! ### 局部辅助引理区（仅限 `private theorem` / `private def`） -/


/-! ### 翻译器稳态生成的锁定必考题签名（严禁修改签名行） -/

/-- 必考题 1（非空真见证）：证明 `assume_env` 输入前提本身可满足、绝非空真。 -/
theorem env_realizable (p : Params) (hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  cases p with
  | mk WIDTH =>
    dsimp only [valid_params] at hp
    subst hp
    refine ⟨{
      rst      := Signal.const 0
      en       := Signal.const 0
      load     := Signal.const 0
      load_val := Signal.const 0
      limit    := Signal.const 0
    }, ?_⟩
    intro t
    simp [Signal.const, VVal.isTwoState, FourVec.isTwoState]
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）：证明 `rtl` 在一切合法参数与合法输入流下严格满足 `spec`。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  cases p with
  | mk WIDTH =>
    dsimp only [valid_params] at hp
    subst hp
    intro inp h_env
    rcases inp with ⟨rst, en, load, load_val, limit⟩
    -- 归一化参数位宽投影，使位级求解器直接识别常数位宽 1 与 4
    change wire 1 at rst en load
    change wire 4 at load_val limit
    dsimp only [assume_env] at h_env
    dsimp only [rtl, spec]
    intro t
    have h_in := h_env t
    clear h_env
    simp only [assign, always_posedge_succ]
    -- 将第 t 拍的寄存器状态与当拍各输入信号抽象为自由四态符号变量并拆解为双 BitVec 平面
    generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 4) = cnt_t
    revert h_in
    generalize rst t      = rst_v
    generalize en t       = en_v
    generalize load t     = load_v
    generalize load_val t = lv_v
    generalize limit t    = lim_v
    rcases cnt_t  with ⟨⟨cntv, cntx⟩⟩
    rcases rst_v  with ⟨⟨rstv, rstx⟩⟩
    rcases en_v   with ⟨⟨env, enx⟩⟩
    rcases load_v with ⟨⟨ldv, ldx⟩⟩
    rcases lv_v   with ⟨⟨lvv, lvx⟩⟩
    rcases lim_v  with ⟨⟨limv, limx⟩⟩
    intro h_in
    -- 逐条闭合组合输出标志与四级优先级状态转移分支
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
    · v05_decide
    · intros; (try v05_decide) <;> bv_decide
    · intros; (try v05_decide) <;> bv_decide
    · intros; (try v05_decide) <;> bv_decide
    · intros; (try v05_decide) <;> bv_decide
    · intros; (try v05_decide) <;> bv_decide
  -- [PROOF_END]

end MinSeqCounter
