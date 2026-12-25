/-
  MinSeqCounter_Spec
  [Step 3: 基于 MinSeqCounter_Ports 与设计需求独立盲写的受约束功能规格]

  职责边界：
  - 仅 `import MinSeqCounter_Ports`，完全不依赖、不读取 `MinSeqCounter_Rtl`；
  - 严格按 `spgen` 规范暴露三个固定名称的命题定义：`valid_params`、`assume_env`、`spec`。
-/
import MinSeqCounter_Ports

open Verilog05

namespace MinSeqCounter

/-- 【标准接口 1：参数合法域】验证默认综合参数位宽 `WIDTH = 4`。 -/
def valid_params (p : Params) : Prop :=
  p.WIDTH = 4

/-- 【标准接口 2：全局输入环境前提】所有输入端口在任意周期 `t` 均为无 `X/Z` 的确定二值信号。 -/
def assume_env (p : Params) (inp : InputPorts p) : Prop :=
  ∀ (t : Nat),
    (inp.rst t).isTwoState = true ∧
    (inp.en t).isTwoState = true ∧
    (inp.load t).isTwoState = true ∧
    (inp.load_val t).isTwoState = true ∧
    (inp.limit t).isTwoState = true

/-- 【标准接口 3：核心功能规格】带同步高有效复位、同步并行加载与上限饱和保护的无符号时序计数器行为契约：
    - 组合标志 `at_limit`：当拍等于 `count >=ᵥ limit` 的四态无符号比较结果；
    - 时序寄存器 `count` 从第 `t` 拍到第 `t + 1` 拍遵循四级优先级状态转移：
      1. 同步复位（最高优先级）：`rst = 1` 时清零为 `0`；
      2. 同步加载（次高优先级）：`rst = 0` 且 `load = 1` 时加载当拍 `load_val`；
      3. 使能计数与饱和保护：`rst = 0`、`load = 0`、`en = 1` 且旧态 `count` 为确定二值态时，
         若 `count <ᵥ limit` 为真则自增 `1`，若 `count >=ᵥ limit` 为真则饱和钳位为 `limit`；
      4. 禁用保持：`rst = 0`、`load = 0` 且 `en = 0` 时保持当拍 `count` 不变。 -/
def spec (p : Params) (inp : InputPorts p) (out : OutputPorts p) : Prop :=
  ∀ (t : Nat),
    (out.at_limit t = ((out.count t) >=ᵥ (inp.limit t))) ∧
    (inp.rst t = 1 →
      out.count (t + 1) = 0) ∧
    (inp.rst t = 0 →
      inp.load t = 1 →
      out.count (t + 1) = inp.load_val t) ∧
    ((out.count t).isTwoState = true →
      inp.rst t = 0 →
      inp.load t = 0 →
      inp.en t = 1 →
      ((out.count t) <ᵥ (inp.limit t)) = 1 →
      out.count (t + 1) = (out.count t) + 1) ∧
    ((out.count t).isTwoState = true →
      inp.rst t = 0 →
      inp.load t = 0 →
      inp.en t = 1 →
      ((out.count t) >=ᵥ (inp.limit t)) = 1 →
      out.count (t + 1) = inp.limit t) ∧
    (inp.rst t = 0 →
      inp.load t = 0 →
      inp.en t = 0 →
      out.count (t + 1) = out.count t)

end MinSeqCounter
