/-
  MinVecMaxMerge_Spec
  [Step 3: 翻译器自 Ports 生成 Virtual Frame 签名壳 -> 由 SPEC-LLM 对 RTL 盲写填空]

  职责边界：
  - 仅 `import MinVecMaxMerge_Ports`，**完全不依赖、不读取 `MinVecMaxMerge_Rtl`**；
  - 严格按工程规范暴露三个固定名称的命题定义：`valid_params`、`assume_env`、`spec`。
-/
import MinVecMaxMerge_Ports

open Verilog05

namespace MinVecMaxMerge

/-- 【标准接口 1：参数合法域】本模块对任意自然数 `N, ELEM_W` 均良定义。 -/
def valid_params (_p : Params) : Prop :=
  True

/-- 【标准接口 2：输入环境前提】输入向量 `v1`、`v2` 在各时钟周期上均为不含 `X/Z` 未知态的确定二值信号。 -/
def assume_env (p : Params) (inp : InputPorts p) : Prop :=
  ∀ (t : Nat), (inp.v1 t).isTwoState = true ∧ (inp.v2 t).isTwoState = true

/-- 【标准接口 3：核心功能规格】对任意周期 `t` 与任意通道 `k < p.N`，
    输出 `v3` 在第 `k` 通道的切片无 `X/Z`，且其无符号数值等于 `v1[k]` 与 `v2[k]` 的最大值。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat) (k : Nat), k < p.N →
    let e1 := VVal.slice (k * p.ELEM_W) p.ELEM_W (inp.v1 t)
    let e2 := VVal.slice (k * p.ELEM_W) p.ELEM_W (inp.v2 t)
    let e3 := VVal.slice (k * p.ELEM_W) p.ELEM_W (out.v3 t)
    e3.isTwoState = true ∧
    e3.valOf.toNat = Nat.max e1.valOf.toNat e2.valOf.toNat

end MinVecMaxMerge
