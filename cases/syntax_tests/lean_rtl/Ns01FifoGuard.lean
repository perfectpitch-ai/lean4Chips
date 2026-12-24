/-
  SyntaxTests.Ns01FifoGuard
  对应 `cases/nonsynth/verilog/ns01_fifo_guard_debug.v` 的**纯硬件主模型文件**。

  演示架构原则（主硬件与不可综合 Debug 代码双文件分离）：
  - 本文件仅保留可综合同步 FIFO 计数器硬件逻辑（及被剥离的 `#1` NBA 波形观察延时标记 `stripNbaDelay 1`）；
  - 原 `.v` 中由 `` `ifdef ENABLE_DEBUG `` 包裹的 `$display`、`$time` 与 `$stop` 全部剥离至独立伴随文件
    `Ns01FifoGuardDebug.lean`，使本硬件模型在综合等价与纯数据通路证明中保持 100% 纯净无干扰。
-/
import Verilog05.NonSynth

namespace SyntaxTests

open Verilog05

/-- `ns01_fifo_guard_debug` 输入端口束（主采样时钟 `clk` 对应离散周期 `t : Nat`）。 -/
structure Ns01In where
  rst  : wire 1
  push : wire 1
  pop  : wire 1
  din  : wire 8

/-- `ns01_fifo_guard_debug` 输出端口束。 -/
structure Ns01Out where
  full      : wire 1
  empty     : wire 1
  count     : reg 3
  last_push : reg 8

/-- 供伴随 Debug/断言文件只读观测的内部白盒探针束（不影响对外 `Ns01Out` 端口签名）。 -/
structure Ns01Probes where
  do_push       : wire 1
  do_pop        : wire 1
  next_count    : wire 3
  overflow_err  : wire 1
  underflow_err : wire 1

/-- 单拍寄存器状态对 `(count, last_push)`。 -/
abbrev Ns01State : Type := VVal .unsigned 3 × VVal .unsigned 8

/-- 单拍纯组合与状态步进核（抽取以便归纳不变式直接复用）。 -/
@[simp] def ns01Step (inp : Ns01In) (t : Nat) (st : Ns01State) : Ns01State :=
  let cnt  := st.1
  let last := st.2
  let full_v  := VVal.eq cnt (4 : VVal .unsigned 3)
  let empty_v := VVal.eq cnt (0 : VVal .unsigned 3)
  let do_push_v := VVal.land (inp.push t) (VVal.lor (VVal.lnot full_v) (inp.pop t))
  let do_pop_v  := VVal.land (inp.pop t) (VVal.lnot empty_v)
  let sel := do_push_v ++ do_pop_v
  let next_cnt :=
    vif (VVal.eq sel (2 : VVal .unsigned 2)) (cnt + (1 : VVal .unsigned 3))
      (vif (VVal.eq sel (1 : VVal .unsigned 2)) (cnt - (1 : VVal .unsigned 3)) cnt)
  -- 对照 [S1]: `count <= #`DLY ...; last_push <= #`DLY ...;`
  vif (inp.rst t)
    (stripNbaDelay 1 (0 : VVal .unsigned 3), stripNbaDelay 1 (0 : VVal .unsigned 8))
    (stripNbaDelay 1 next_cnt,
     vif do_push_v (stripNbaDelay 1 (inp.din t)) last)

/-- 带内部只读白盒探针的 `ns01_fifo_guard` 模型（供伴随 Debug 文件 `attachDebug` 挂载）。 -/
def ns01_fifo_guard_probed : ProbedModule Ns01In Ns01Out Ns01Probes :=
  ProbedModule.mk fun inp =>
    let regs : Signal Ns01State := always_posedge (ns01Step inp)
    let count     : reg 3 := fun t => (regs t).1
    let last_push : reg 8 := fun t => (regs t).2
    -- 对照 [C1]: 组合满空标志与有效推弹信号
    let full  : wire 1 := assign fun t => count t ==ᵥ (4 : VVal .unsigned 3)
    let empty : wire 1 := assign fun t => count t ==ᵥ (0 : VVal .unsigned 3)
    let do_push : wire 1 := assign fun t => (inp.push t) &&ᵥ ((!ᵥ (full t)) ||ᵥ (inp.pop t))
    let do_pop  : wire 1 := assign fun t => (inp.pop t) &&ᵥ (!ᵥ (empty t))
    let sel : wire 2 := do_push ++ do_pop
    let next_count : wire 3 := assign fun t =>
      (sel t ==ᵥ (2 : VVal .unsigned 2)) ?ᵥ (count t + (1 : VVal .unsigned 3)) :
      ((sel t ==ᵥ (1 : VVal .unsigned 2)) ?ᵥ (count t - (1 : VVal .unsigned 3)) : count t)
    -- 对照 [C2]: 协议违例检测线网
    let overflow_err  : wire 1 := assign fun t =>
      (!ᵥ (inp.rst t)) &&ᵥ (inp.push t) &&ᵥ (full t) &&ᵥ (!ᵥ (inp.pop t))
    let underflow_err : wire 1 := assign fun t =>
      (!ᵥ (inp.rst t)) &&ᵥ (inp.pop t) &&ᵥ (empty t)
    ({ full := full, empty := empty, count := count, last_push := last_push },
     { do_push := do_push, do_pop := do_pop, next_count := next_count,
       overflow_err := overflow_err, underflow_err := underflow_err })

/-- 对外零污染的标准纯硬件模块 `Module Ns01In Ns01Out`（可直接参与上层纯 RTL `Module.instantiate`）。 -/
def ns01_fifo_guard : Module Ns01In Ns01Out :=
  ns01_fifo_guard_probed.toModule

end SyntaxTests
