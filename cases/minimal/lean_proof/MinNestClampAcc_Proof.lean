/-
  MinNestClampAcc_Proof
  [Step 4: 翻译器稳态生成的锁定定理签名与默认自动策略外壳（含子模块已证契约导入）]
  注意：
  - 翻译器已从 AST 层次关系自动导入子模块证明 `import MinClampUnit_Proof`（其暴露统一签名 `MinClampUnit.satisfies_spec`）；
  - 定理签名 `env_realizable` 与 `satisfies_spec` 已由翻译器锁定，严禁修改签名行；
  - 协同证明智能体仅允许在局部辅助引理区添加 `private` 引理，并修改 `[PROOF_START .. PROOF_END]` 之间的证明体。
-/
import MinNestClampAcc_Rtl
import MinNestClampAcc_Spec
import MinClampUnit_Proof

open Verilog05

namespace MinNestClampAcc

/-! ### 局部辅助引理区（仅限 `private theorem` / `private def`） -/


/-! ### 翻译器稳态生成的锁定必考题签名（严禁修改签名行） -/

/-- 必考题 1（非空真见证）：证明 `assume_env` 输入前提本身可满足、绝非空真。 -/
theorem env_realizable (p : Params) (hp : valid_params p) :
    ∃ (inp : InputPorts p), assume_env p inp := by
  -- [PROOF_START: env_realizable]
  let _ := hp
  refine ⟨{
    rst    := Signal.const 0
    en     := Signal.const 0
    a      := Signal.const 0
    b      := Signal.const 0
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
  cases p with
  | mk WIDTH =>
    dsimp [valid_params] at hp
    subst hp
    intro inp h_env
    rcases inp with ⟨rst, en, a, b, hi_lim⟩
    change wire 1 at rst en
    change wire 8 at a b hi_lim
    dsimp only [assume_env] at h_env
    dsimp only [rtl, spec]
    intro t
    have h_in := h_env t
    simp only [Module.instantiate, portWire, assign, always_posedge_succ]
    -- 复用子模块已证契约定理 `MinClampUnit.satisfies_spec`（不展开子模块内部 `MinClampUnit.rtl`）
    have h_sub_a := MinClampUnit.satisfies_spec { WIDTH := 8 }
      (by simp [MinClampUnit.valid_params])
      { din := assign a, hi_lim := assign hi_lim }
      (by dsimp only [MinClampUnit.assume_env]; intro s; have hs := h_env s; simp only [assign]; exact ⟨hs.2.2.1, hs.2.2.2.2⟩)
    have h_sub_b := MinClampUnit.satisfies_spec { WIDTH := 8 }
      (by simp [MinClampUnit.valid_params])
      { din := assign b, hi_lim := assign hi_lim }
      (by dsimp only [MinClampUnit.assume_env]; intro s; have hs := h_env s; simp only [assign]; exact ⟨hs.2.2.2.1, hs.2.2.2.2⟩)
    dsimp only [MinClampUnit.spec] at h_sub_a h_sub_b
    have h_sub_a_t := h_sub_a t
    have h_sub_b_t := h_sub_b t
    clear h_sub_a h_sub_b
    simp only [assign] at h_sub_a_t h_sub_b_t
    -- 将双通道子模块实例调用整体抽象为输出信号束，屏蔽子模块内部实现细节
    revert h_sub_a_t h_sub_b_t
    generalize ((MinClampUnit.rtl { WIDTH := 8 }).inst { din := assign a, hi_lim := assign hi_lim }) = sub_a
    generalize ((MinClampUnit.rtl { WIDTH := 8 }).inst { din := assign b, hi_lim := assign hi_lim }) = sub_b
    intro h_sub_a_t h_sub_b_t
    -- 将第 t 拍父模块寄存器历史态与当拍各端口值概括为四态位向量平面
    generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 9) = q_t
    revert h_in h_sub_a_t h_sub_b_t
    generalize sub_a.dout t = da_v
    generalize sub_a.clamped t = ca_v
    generalize sub_b.dout t = db_v
    generalize sub_b.clamped t = cb_v
    change VVal .unsigned 8 at da_v db_v
    change VVal .unsigned 1 at ca_v cb_v
    generalize rst t = rst_v
    generalize en t = en_v
    generalize a t = a_v
    generalize b t = b_v
    generalize hi_lim t = hi_v
    rcases q_t with ⟨⟨qv, qx⟩⟩
    rcases da_v with ⟨⟨dav, dax⟩⟩
    rcases ca_v with ⟨⟨cav, cax⟩⟩
    rcases db_v with ⟨⟨dbv, dbx⟩⟩
    rcases cb_v with ⟨⟨cbv, cbx⟩⟩
    rcases rst_v with ⟨⟨rstv, rstx⟩⟩
    rcases en_v with ⟨⟨env, enx⟩⟩
    rcases a_v with ⟨⟨av, ax⟩⟩
    rcases b_v with ⟨⟨bv, bx⟩⟩
    rcases hi_v with ⟨⟨hiv, hix⟩⟩
    intro h_in h_sub_a_t h_sub_b_t
    refine ⟨?_, ?_, ?_, ?_⟩
    · v05_decide
    · intros; v05_decide
    · intros; v05_decide
    · intros; v05_decide
  -- [PROOF_END]

end MinNestClampAcc
