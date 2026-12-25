/-
  FatalVecAdd_Disproof
  [Step 4B: 证明失败后的标准形式化证伪报告（Refutation / Counterexample Certificate）]

  当 `FatalVecAdd_Proof.lean` 中的 `satisfies_spec` 被 `v05_decide` 拦截并爆出反例后，
  在禁止篡改 `_Spec` 与 `_Rtl` 的铁律下，验证侧可以通过构造该反例激励流，在 Lean 4 内核中
  **100% 形式化证伪 `satisfies_spec`（即证明 `¬ (∀ inp, assume_env p inp → spec p inp (rtl p inp))`）**，
  向硬件团队出具无可辩驳的数学级 Bug 实锤报告！
-/
import FatalVecAdd_Rtl
import FatalVecAdd_Spec

open Verilog05

namespace FatalVecAdd

/-- 具体反例激励流：全程 `rst = 0`，`a = 8'd10`，`b = 8'd3`。
    - 按 `spec`（加法）：第 `1` 拍输出 `y(1)` 应当等于 `10 + 3 = 13`（`8'h0D`）；
    - 按 `rtl`（误写为减法）：第 `1` 拍实际输出 `y(1) = 10 - 3 = 7`（`8'h07`）！ -/
def counterexample_inp : InputPorts {} where
  rst := Signal.const 0
  a   := Signal.const 10
  b   := Signal.const 3

-- 编译期波形差异直观快照：RTL 第 1 拍输出 `7` ≠ SPEC 要求的 `13`
#guard (rtl {} counterexample_inp).y 1 == (7 : VVal .unsigned 8)
#guard (rtl {} counterexample_inp).y 1 != (13 : VVal .unsigned 8)

/-- 【内核级形式化证伪定理】证明在默认 8-bit 配置下，`rtl` **严格违反** `spec`（即原 `satisfies_spec` 命题为假，绝无可能被证出）！ -/
theorem rtl_violates_spec :
    ¬ (∀ (inp : InputPorts {}), assume_env {} inp → spec {} inp (rtl {} inp)) := by
  intro h_all
  -- 1. 验证反例激励 `counterexample_inp` 完全满足合法二值环境前提 `assume_env`
  have h_env : assume_env {} counterexample_inp := by
    intro t
    simp [counterexample_inp, Signal.const, VVal.isTwoState, FourVec.isTwoState]
  -- 2. 若 `h_all` 成立，则在第 `t = 0` 拍（`rst 0 = 0`）推导出第 `1` 拍输出必须等于 `10 + 3`
  have h_spec_at_0 := (h_all counterexample_inp h_env 0).2 rfl
  -- 3. 然而展开 `rtl` 在第 `1` 拍的实际计算值 `10 - 3 = 7` 与 `10 + 3 = 13` 矛盾！
  revert h_spec_at_0
  decide

end FatalVecAdd
