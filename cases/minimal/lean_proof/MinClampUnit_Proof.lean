/-
  MinClampUnit_Proof
  [Step 4: 翻译器稳态生成的锁定定理签名与默认自动策略外壳]
  注意：
  - 定理签名 `env_realizable` 与 `satisfies_spec` 已由翻译器锁定，严禁修改签名行；
  - 协同证明智能体仅允许在局部辅助引理区添加 `private` 引理，并修改 `[PROOF_START .. PROOF_END]` 之间的证明体。
-/
import MinClampUnit_Rtl
import MinClampUnit_Spec

open Verilog05

namespace MinClampUnit

/-! ### 局部辅助引理区（仅限 `private theorem` / `private def`） -/


/-! ### 翻译器稳态生成的锁定必考题签名（严禁修改签名行） -/

/-- 必考题 1（非空真见证）：证明 `assume_env` 输入前提本身可满足、绝非空真。 -/
theorem env_realizable (p : Params) (hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  -- 展开参数约束并以全 0 常量信号流构造合法二值输入见证
  cases p with
  | mk WIDTH =>
    dsimp only [valid_params] at hp
    subst hp
    refine ⟨{
      din    := Signal.const 0
      hi_lim := Signal.const 0
    }, ?_⟩
    dsimp only [assume_env]
    intro t
    simp [Signal.const, VVal.isTwoState, FourVec.isTwoState]
  -- [PROOF_END]

/-- 必考题 2（核心满足性定理）：证明 `rtl` 在一切合法参数与合法输入流下严格满足 `spec`。 -/
theorem satisfies_spec (p : Params) (hp : valid_params p) :
    ∀ (inp : InputPorts p), assume_env p inp → spec p inp (rtl p inp) := by
  -- [PROOF_START: satisfies_spec]
  -- 归一化参数位宽 WIDTH = 8，逐拍抽象为四态双 BitVec 平面后由 v05_decide 判定闭合
  cases p with
  | mk WIDTH =>
    dsimp only [valid_params] at hp
    subst hp
    intro inp h_env
    rcases inp with ⟨din, hi_lim⟩
    change wire 8 at din hi_lim
    dsimp only [assume_env] at h_env
    dsimp only [rtl, spec]
    intro t
    have h_in := h_env t
    simp only [assign]
    revert h_in
    generalize din t    = d_v
    generalize hi_lim t = h_v
    rcases d_v with ⟨⟨dv, dx⟩⟩
    rcases h_v with ⟨⟨hv, hx⟩⟩
    intro h_in
    refine ⟨?_, ?_, ?_⟩
    · v05_decide
    · intro h_gt
      v05_decide
    · intro h_le
      v05_decide
  -- [PROOF_END]

end MinClampUnit
