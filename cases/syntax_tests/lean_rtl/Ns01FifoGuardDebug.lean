/-
  SyntaxTests.Ns01FifoGuardDebug
  对应 `cases/syntax_tests/rtl/ns01_fifo_guard_debug.v` 中 `` `ifdef ENABLE_DEBUG `` 部分的**独立伴随文件**。

  验证闭环内容：
  1. 将 `$display`、`$time` 与 `$stop` 封装为独立 `DebugSidecar`，可通过 `ENABLE_DEBUG : Bool` 自由开关；
  2. `#guard` 核验：正常激励日志与 `iverilog -g2005 -DENABLE_DEBUG` 逐字符完全一致；关闭宏时日志为空；
     违例溢出激励在第 5 拍（`t = 55`）精确打印错误并触发 `$stop` 停机；
  3. 形式化安全证明（零 `sorry`）：证明在满足合法推弹协议的任意无限输入流下，`stopFlag` 恒为 `0`（`$stop` 永不触发），
     并附带具体非空真激励见证定理 `ns01_safe_env_witness`（杜绝空真伪证明）。
-/
import Ns01FifoGuard

namespace SyntaxTests

open Verilog05

/-- 对照 [D1]: `` `ifdef ENABLE_DEBUG `` 伴随日志与 `$stop` 断言观察器。
    时钟周期 `10ns`，首个上升沿位于 `t = 5ns`（与 `tb_ns01_ns02.v` 中 `forever #5 clk = ~clk` 一一对应）。 -/
def ns01_debug_sidecar (unitsPerCycle : Nat := 10) (offset : Nat := 5) :
    DebugSidecar Ns01In Ns01Out Ns01Probes where
  observe inp out prb :=
    let tm := sys_time unitsPerCycle offset
    SysTrace.merge [
      sys_display_if (Signal.land (Signal.lnot inp.rst) prb.do_push) (fun t =>
        s!"[NS01 t={(tm t).fmtDec}] PUSH din={(inp.din t).fmtHex} next_cnt={(prb.next_count t).fmtDec}"),
      sys_display_if prb.overflow_err (fun t =>
        s!"[NS01 t={(tm t).fmtDec}] FATAL: FIFO_OVERFLOW cnt={(out.count t).fmtDec} din={(inp.din t).fmtHex}"),
      sys_stop_if prb.overflow_err "ns01_fifo_guard_debug.v:52",
      sys_display_if prb.underflow_err (fun t =>
        s!"[NS01 t={(tm t).fmtDec}] FATAL: FIFO_UNDERFLOW"),
      sys_stop_if prb.underflow_err "ns01_fifo_guard_debug.v:56"
    ]

/-! ### 1. 与 `iverilog -g2005 -DENABLE_DEBUG` 的逐字符控制台日志与停机互锁校验 -/

/-- 对照 `tb_ns01_ns02.v` 的 7 拍正常推弹激励（第 0 拍复位，1..4 拍推满 4 项，第 5 拍满态同拍推弹，第 6 拍弹出 1 项）。 -/
def ns01NormalStim : Ns01In where
  rst  := Signal.ofList 0 [1, 0, 0, 0, 0, 0, 0]
  push := Signal.ofList 0 [0, 1, 1, 1, 1, 1, 0]
  pop  := Signal.ofList 0 [0, 0, 0, 0, 0, 1, 1]
  din  := Signal.ofList 0 [0x00, 0xa1, 0xb2, 0xc3, 0xd4, 0xe5, 0x00]

#guard
  let (out, trOn) := attachDebug ns01_fifo_guard_probed (ns01_debug_sidecar) true ns01NormalStim
  let (_, trOff)  := attachDebug ns01_fifo_guard_probed (ns01_debug_sidecar) false ns01NormalStim
  let expectedLog :=
    "[NS01 t=15] PUSH din=a1 next_cnt=1\n" ++
    "[NS01 t=25] PUSH din=b2 next_cnt=2\n" ++
    "[NS01 t=35] PUSH din=c3 next_cnt=3\n" ++
    "[NS01 t=45] PUSH din=d4 next_cnt=4\n" ++
    "[NS01 t=55] PUSH din=e5 next_cnt=4\n"
  SysTrace.renderConsole 7 trOn == expectedLog &&
  SysTrace.renderConsole 7 trOff == "" &&
  out.full 7 == 0 && out.empty 7 == 0 && out.count 7 == 3 && out.last_push 7 == 0xe5

/-- 构造违例溢出激励：第 5 拍（`t = 55`）FIFO 已满（`count = 4`）但只 `push` 不 `pop`，验证 `$stop` 立即拦截停机。 -/
def ns01OverflowStim : Ns01In where
  rst  := Signal.ofList 0 [1, 0, 0, 0, 0, 0, 0]
  push := Signal.ofList 0 [0, 1, 1, 1, 1, 1, 1]
  pop  := Signal.ofList 0 [0, 0, 0, 0, 0, 0, 0]
  din  := Signal.ofList 0 [0x00, 0xa1, 0xb2, 0xc3, 0xd4, 0xff, 0x11]

#guard
  let (_, trErr) := attachDebug ns01_fifo_guard_probed (ns01_debug_sidecar) true ns01OverflowStim
  let expectedAbortLog :=
    "[NS01 t=15] PUSH din=a1 next_cnt=1\n" ++
    "[NS01 t=25] PUSH din=b2 next_cnt=2\n" ++
    "[NS01 t=35] PUSH din=c3 next_cnt=3\n" ++
    "[NS01 t=45] PUSH din=d4 next_cnt=4\n" ++
    "[NS01 t=55] FATAL: FIFO_OVERFLOW cnt=4 din=ff\n"
  -- 第 5 拍触发 `$stop` 后，第 6 拍的 `0x11` 推入绝不会被继续打印！
  SysTrace.renderConsole 7 trErr == expectedAbortLog &&
  trErr.stopFlag 5 == 1

#eval SysTrace.renderConsole 7 (attachDebug ns01_fifo_guard_probed (ns01_debug_sidecar) true ns01NormalStim).2

/-! ### 2. `$stop` 调试陷阱升格为形式化安全属性定理（含非空真见证，零 `sorry`） -/

/-- 上游调用方合法握手机制环境假设：
    - 第 0 拍施加确定高电平同步复位（`rst 0 = 1`）；
    - 从第 1 拍起控制信号为确定二值，且当 `full` 为 `1` 时若 `push = 1` 必须同时 `pop = 1`，当 `empty` 为 `1` 时不得令 `pop = 1`。 -/
def Ns01LegalEnv (inp : Ns01In) : Prop :=
  let out := ns01_fifo_guard inp
  inp.rst 0 = 1 ∧
  ∀ t, t ≥ 1 →
    (inp.rst t).isTwoState = true ∧
    (inp.push t).isTwoState = true ∧
    (inp.pop t).isTwoState = true ∧
    (out.full t = 1 → inp.push t = 1 → inp.pop t = 1) ∧
    (out.empty t = 1 → inp.pop t = 0)

/-- 单步位级核心引理：只要当前计数器 `cnt` 为二值且 `≤ 4`，则无论当拍输入如何，下一拍 `cnt` 依然保持二值且 `≤ 4`！ -/
theorem ns01Step_preserves_count_bound
    (rst_v push_v pop_v : VVal .unsigned 1)
    (din_v : VVal .unsigned 8)
    (cnt : VVal .unsigned 3) (last : VVal .unsigned 8)
    (hr : rst_v.isTwoState = true)
    (hps : push_v.isTwoState = true)
    (hpp : pop_v.isTwoState = true)
    (hc : cnt.isTwoState = true)
    (hle : cnt.vec.val ≤ 4#3) :
    let inp : Ns01In := { rst := fun _ => rst_v, push := fun _ => push_v, pop := fun _ => pop_v, din := fun _ => din_v }
    let st' := ns01Step inp 0 (cnt, last)
    st'.1.isTwoState = true ∧ st'.1.vec.val ≤ 4#3 := by
  rcases rst_v with ⟨⟨rv, rx⟩⟩
  rcases push_v with ⟨⟨psv, psx⟩⟩
  rcases pop_v with ⟨⟨ppv, ppx⟩⟩
  rcases cnt with ⟨⟨cv, cx⟩⟩
  v05_decide

/-- 单拍无 `$stop` 位级闭合引理：当控制输入为二值、`cnt` 为二值且满足合法满空握手机制时，当拍溢出与下溢错误均恒为 `0`。 -/
theorem ns01_step_no_stop_bitvec
    (rst_v push_v pop_v : VVal .unsigned 1)
    (cnt : VVal .unsigned 3)
    (hr : rst_v.isTwoState = true)
    (hps : push_v.isTwoState = true)
    (hpp : pop_v.isTwoState = true)
    (hc : cnt.isTwoState = true)
    (h_no_ovf : VVal.eq cnt (4 : VVal .unsigned 3) = 1 → push_v = 1 → pop_v = 1)
    (h_no_udf : VVal.eq cnt (0 : VVal .unsigned 3) = 1 → pop_v = 0) :
    let full_v  := VVal.eq cnt (4 : VVal .unsigned 3)
    let empty_v := VVal.eq cnt (0 : VVal .unsigned 3)
    let ovf := VVal.assignTo 1 .unsigned
      (VVal.land (VVal.land (VVal.land (VVal.lnot rst_v) push_v) full_v) (VVal.lnot pop_v))
    let udf := VVal.assignTo 1 .unsigned
      (VVal.land (VVal.land (VVal.lnot rst_v) pop_v) empty_v)
    ovf.isSimTrue = false ∧ udf.isSimTrue = false := by
  rcases rst_v with ⟨⟨rv, rx⟩⟩
  rcases push_v with ⟨⟨psv, psx⟩⟩
  rcases pop_v with ⟨⟨ppv, ppx⟩⟩
  rcases cnt with ⟨⟨cv, cx⟩⟩
  v05_decide

/-- 归纳定理：在第 0 拍复位且后续控制输入二值的前提下，对所有周期 `t ≥ 1`，计数器状态 `count t` 始终为二值且不超过容量 `4`。 -/
theorem ns01_count_invariant (inp : Ns01In) (h_env : Ns01LegalEnv inp) :
    ∀ t, t ≥ 1 →
      let regs := always_posedge (ns01Step inp)
      (regs t).1.isTwoState = true ∧ (regs t).1.vec.val ≤ 4#3 := by
  rcases h_env with ⟨hrst0, hstep_env⟩
  apply always_posedge_invariant
    (P := fun st => st.1.isTwoState = true ∧ st.1.vec.val ≤ 4#3)
    (next := ns01Step inp)
    (t₀ := 1)
  · -- 基例 `t = 1`：第 0 拍 `inp.rst 0 = 1` 将计数器同步清零为确定态 `0 ≤ 4`
    change (ns01Step inp 0 HasInitX.initX).1.isTwoState = true ∧
           (ns01Step inp 0 HasInitX.initX).1.vec.val ≤ 4#3
    simp [ns01Step, hrst0]
  · -- 归纳步 `t → t + 1`（`t ≥ 1`）
    intro t ht ⟨hc_ts, hc_le⟩
    obtain ⟨hr, hps, hpp, _, _⟩ := hstep_env t ht
    have hpres := ns01Step_preserves_count_bound
      (inp.rst t) (inp.push t) (inp.pop t) (inp.din t)
      (always_posedge (ns01Step inp) HasInitX.initX t).1
      (always_posedge (ns01Step inp) HasInitX.initX t).2
      hr hps hpp hc_ts hc_le
    simpa [ns01Step] using hpres

/-- 【核心形式化安全定理】在任意满足 `Ns01LegalEnv` 的无限周期输入下，
    无论伴随宏 `ENABLE_DEBUG` 是否开启，调试侧通道中的 `$stop` 异常陷阱在所有工作周期 `t ≥ 1` 上永不触发！ -/
theorem ns01_legal_protocol_never_stops
    (inp : Ns01In) (enableDebug : Bool) (h_env : Ns01LegalEnv inp) :
    ∀ t, t ≥ 1 →
      (attachDebug ns01_fifo_guard_probed (ns01_debug_sidecar) enableDebug inp).2.stopFlag t = 0 := by
  intro t ht
  cases enableDebug
  · -- `enableDebug = false` 时伴随事件流恒为空，`stopFlag` 直接规约为 `0`
    simp [attachDebug, SysTrace.stopFlag, SysTrace.hasStopAt, SysTrace.empty]
  · -- `enableDebug = true` 时结合计数器二值不变式与单拍位级安全引理闭合
    have hcnt := (ns01_count_invariant inp h_env t ht).1
    rcases h_env with ⟨_, hstep_env⟩
    obtain ⟨hr, hps, hpp, hovf, hudf⟩ := hstep_env t ht
    have h_safe := ns01_step_no_stop_bitvec
      (inp.rst t) (inp.push t) (inp.pop t)
      (always_posedge (ns01Step inp) HasInitX.initX t).1
      hr hps hpp hcnt hovf hudf
    rcases h_safe with ⟨hno_ovf, hno_udf⟩
    let out := (ns01_fifo_guard_probed.run inp).1
    let prb := (ns01_fifo_guard_probed.run inp).2
    have h1 : (prb.overflow_err t).isSimTrue = false := by
      simpa [prb, ns01_fifo_guard_probed] using hno_ovf
    have h2 : (prb.underflow_err t).isSimTrue = false := by
      simpa [prb, ns01_fifo_guard_probed] using hno_udf
    have h_obs : ((ns01_debug_sidecar).observe inp out prb).hasStopAt t = false := by
      dsimp only [ns01_debug_sidecar, SysTrace.hasStopAt, SysTrace.merge,
        List.foldr, sys_display_if, sys_stop_if]
      rw [h1, h2]
      cases ((Signal.land (Signal.lnot inp.rst) prb.do_push t).isSimTrue) <;> rfl
    change (if ((ns01_debug_sidecar).observe inp out prb).hasStopAt t then (1 : VVal .unsigned 1) else 0) = 0
    rw [h_obs]
    rfl

/-- 【非空真性见证定理 Non-Vacuity Witness】
    显式构造一组真实产生数据入队的合法激励（第 0 拍复位，第 1 拍推入 `0xa1`，后续静默保持），
    证明 `Ns01LegalEnv` 前置假设绝非自相矛盾（严格排除 `False → P` 空真伪证明）！ -/
theorem ns01_legal_protocol_witness :
    ∃ inp : Ns01In, Ns01LegalEnv inp ∧ inp.push 1 = 1 := by
  let wInp : Ns01In := {
    rst  := fun t => if t == 0 then 1 else 0
    push := fun t => if t == 1 then 1 else 0
    pop  := fun _ => 0
    din  := fun _ => 0xa1
  }
  refine ⟨wInp, ?_, rfl⟩
  refine ⟨rfl, ?_⟩
  intro t ht
  have hne0 : (t == 0) = false := by
    cases t with
    | zero => omega
    | succ _ => rfl
  by_cases h1 : t = 1
  · subst h1
    refine ⟨by decide, by decide, by decide, ?_, by decide⟩
    -- 在 `t = 1` 时，第 0 拍复位刚使 `count 1 = 0 != 4`，故 `full 1 = 0`，不会违背满态约束
    intro hfull
    exfalso
    revert hfull
    decide
  · have hne1 : (t == 1) = false := by
      simp [beq_eq_false_iff_ne, h1]
    refine ⟨by simp [wInp, hne0], by simp [wInp, hne1], by simp [wInp], ?_, fun _ => rfl⟩
    intro _ hpush
    exfalso
    simp [wInp, hne1] at hpush
    exact absurd hpush (by decide)

end SyntaxTests
