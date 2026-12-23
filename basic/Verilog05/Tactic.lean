/-
  Verilog05.Tactic
  面向 `Verilog05` 四态硬件模型的专用自动化证明策略 `v05_decide`：
  自动完成结构体外延拆解（`VVal.ext_iff`、`FourVec.ext_iff`、`Prod.mk.injEq`）、
  四态位运算化简（同时保护原生 `BitVec` 符号移位不被展开为 `.toNat`）、
  自动代入二值假设等式（`subst_vars`），并调用经过证书核验的 `bv_decide` SAT 求解器闭合目标。
-/
import Verilog05.Syntax

namespace Verilog05

/-- 一键求解固定位宽 `Verilog05` 四态组合逻辑、动态桶形移位、`+:`/`-:` 切片与单步状态转移目标的自动化策略。
    支持 `v05_decide` 或 `v05_decide [mod_def, ...]`（避免手写 `dsimp` 将 `BitVec` 移位展开为 `.toNat`）。 -/
syntax "v05_decide" (" [" Lean.Parser.Tactic.simpLemma,* "]")? : tactic

macro_rules
  | `(tactic| v05_decide) =>
    `(tactic| (
        -- 第 1 步：将上下文与目标中的 `VVal`、`FourVec` 与二元组等式拆解为底层 `(val, xz)` 双 `BitVec` 平面等式
        try simp only [VVal.ext_iff, FourVec.ext_iff, Prod.mk.injEq] at *
        -- 第 2 步：展开四态算子与 `BitVec.allOnes`，同时显式屏蔽 `ushiftRight_eq'` 等规则，
        -- 防止符号移位 `x >>> y` 被改写为跨越到 `Nat` 域的 `x >>> y.toNat` 而导致 `bv_decide` 无法位爆破
        simp [bne, BitVec.allOnes, -BitVec.ushiftRight_eq', -BitVec.shiftLeft_eq', -BitVec.sshiftRight_eq'] at *
        -- 第 3 步：自动将已化简出的二值假设（如 `ax = 0#32`）代入目标，提前消去四态不确定分支
        try subst_vars
        -- 第 4 步：若目标原先为自定义状态结构体等式，在第 2 步展开结构体构造子后再次拆解内层 `VVal`/`FourVec` 等式并化简
        try simp only [VVal.ext_iff, FourVec.ext_iff, Prod.mk.injEq] at *
        try simp [bne, BitVec.allOnes, -BitVec.ushiftRight_eq', -BitVec.shiftLeft_eq', -BitVec.sshiftRight_eq'] at *
        -- 第 5 步：对常量目标直接由 `rfl`/`decide` 闭合；对含符号变量的单/多合取目标调用经内核证书校验的 `bv_decide` 闭合
        first
        | rfl
        | decide
        | bv_decide
        | (repeat' constructor <;> first | rfl | decide | bv_decide)))
  | `(tactic| v05_decide [$lemmas,*]) =>
    `(tactic| (
        -- 带局部定义展开列表的版本：在受保护的 `simp` 中一并展开模块定义 `$lemmas,*`（避免手写无限制 `dsimp` 破坏异构 `BitVec` 移位）
        try simp only [VVal.ext_iff, FourVec.ext_iff, Prod.mk.injEq] at *
        simp [bne, BitVec.allOnes, -BitVec.ushiftRight_eq', -BitVec.shiftLeft_eq', -BitVec.sshiftRight_eq', $lemmas,*] at *
        try subst_vars
        try simp only [VVal.ext_iff, FourVec.ext_iff, Prod.mk.injEq] at *
        try simp [bne, BitVec.allOnes, -BitVec.ushiftRight_eq', -BitVec.shiftLeft_eq', -BitVec.sshiftRight_eq', $lemmas,*] at *
        first
        | rfl
        | decide
        | bv_decide
        | (repeat' constructor <;> first | rfl | decide | bv_decide)))

end Verilog05
