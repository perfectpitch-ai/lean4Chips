/-
  TbMinVecMaxMerge_Tb
  [不可综合 Testbench 翻译与有限向量形式化验证实验]
  对照 `cases/minimal/tb/tb_min_vec_max_merge.v` 与 `cases/minimal/tb/min_vec_max_merge_vecs.hex`。

  设计要点：
  1. 严格保持被测硬件 `MinVecMaxMerge_Rtl` 纯可综合（零 `SysTasks`/`NonSynth` 侵入），不可综合激励与系统调用完全隔离于 `lean_tb/`；
  2. 完整映射原 `.v` 测试台中的不可综合语法：
     - `forever #5 clk = ~clk` 与 `$time` → `clockGen 5 false` / `sys_time 10 5`
     - `$dumpfile` / `$dumpvars` → `sys_dumpfile` / `sys_dumpvars`
     - `$readmemh`（含注释、`@0` 地址标记、`_` 分隔符与四态 `'bx` 半字节）→ `sys_readmemh`
     - 含 `@(posedge clk)`、`!==` 四态全等比较、`$display`、`err_cnt`、`$stop` 的行为级 `task run_and_check` → `runClosedLoopTB` + `SysTrace`
     - `force v3 = 32'hdead_beef` 与 `release v3` → `withForce`
     - `$finish` → `SysEvent.finish`
  3. 同时展示转换到 Lean 4 后的三重验证效果：
     - 效果 A：零 `IO` 纯函数控制台渲染输出与 `iverilog` 100% 逐字符对齐（`#guard`）；
     - 效果 B：将有限向量 Testbench 升格为纯 Lean 内核 `C3` 级形式化定理（`by decide` 证明全程零 `$stop`、零错误正常 `$finish`）；
     - 效果 C：传统仿真器无法做到的“半符号化有限向量扩展”（固定部分通道激励，对任意符号通道用 `v05_decide` 一次性穷尽证明 $2^{16}$ 种输入组合）。
-/
import Verilog05.NonSynth
import MinVecMaxMerge_Rtl

open Verilog05

namespace TbMinVecMaxMerge

/-! ### 1. 参数、时钟发生器（`forever #5 clk = ~clk`）与 `$readmemh` 四态测试向量 ROM -/

abbrev N : parameter := 4
abbrev ELEM_W : parameter := 8
abbrev TOTAL_W : localparam := N * ELEM_W
abbrev NUM_ROM_VEC : localparam := 6
abbrev TOTAL_STEPS : Nat := 8

/-- 对照 `initial begin clk = 1'b0; forever #5 clk = ~clk; end`：
    半周期为 5ns（微拍 `tick = 4→5, 14→15, 24→25, ...` 处产生 `posedge clk`）。 -/
def clk : wire 1 :=
  clockGen 5 false

/-- 对照采样沿时刻的 `$time`（周期 `10ns`，首拍上升沿偏移 `5ns`，即 `5, 15, 25, ..., 75`）。 -/
def sim_time : wire 64 :=
  sys_time 10 5

/-- 编译期内联的 `cases/minimal/tb/min_vec_max_merge_vecs.hex` 原始文本（保持零文件系统 `IO` 污染）。 -/
def vec_rom_hex : String :=
"// Finite test vector ROM for min_vec_max_merge (N = 4, ELEM_W = 8)
// Format per 96-bit word: {v1[31:0], v2[31:0], exp_v3[31:0]}
@0
10503080_2040307f_20503080 // vec 0: mixed greater/less/equal unsigned lanes
ff007f01_00ff8002_ffff8002 // vec 1: unsigned 0x00/0xff and 0x7f/0x80 sign-bit boundaries
12345678_12345678_12345678 // vec 2: all lanes equal (idempotence)
00000000_ffffffff_ffffffff // vec 3: all-zero vs all-one extremes
2040307f_10503080_20503080 // vec 4: operand swap of vec 0 (commutativity)
10xx3080_2040307f_20xx3080 // vec 5: 4-state 'bx isolation in lane 2 (lanes 3,1,0 stay 2-state)
"

/-- 对照 `$readmemh("cases/minimal/tb/min_vec_max_merge_vecs.hex", vec_rom);`。 -/
def vec_rom : RegMem NUM_ROM_VEC (3 * TOTAL_W) .unsigned :=
  sys_readmemh NUM_ROM_VEC (3 * TOTAL_W) .unsigned vec_rom_hex

/-! ### 2. 行为级 `initial` 过程状态机、`task run_and_check` 与 `force`/`release` 闭环连接 -/

/-- 单步测试激励与期望描述（对应 `initial` 块在每个 `@(posedge clk)` 挂起点准备好的驱动与 `force` 状态）。 -/
structure StepPlan where
  v1       : VVal .unsigned TOTAL_W
  v2       : VVal .unsigned TOTAL_W
  exp_v3   : VVal .unsigned TOTAL_W
  force_v3 : Option (VVal .unsigned TOTAL_W)
  deriving DecidableEq, Repr, Inhabited

/-- 对照 `initial` 主过程块的三阶段调度计划：
    - `step 0..5`：从 `vec_rom[idx]` 切片解包 `{v1, v2, exp_v3}`，无 `force`；
    - `step 6`：激活 `force v3 = 32'hdead_beef;`，驱动 `v1 = 32'h1122_3344, v2 = 32'h5566_7788`；
    - `step 7`：执行 `release v3;`，验证 `v3` 立即恢复为 DUT 真实输出 `32'h5566_7788`。 -/
def planAt (step : Nat) : StepPlan :=
  if step < NUM_ROM_VEC then
    let row := vec_rom step
    { v1       := row⟦3 * TOTAL_W - 1 : 2 * TOTAL_W⟧
      v2       := row⟦2 * TOTAL_W - 1 : TOTAL_W⟧
      exp_v3   := row⟦TOTAL_W - 1 : 0⟧
      force_v3 := none }
  else if step == 6 then
    { v1       := VVal.ofHexStr 32 "1122_3344"
      v2       := VVal.ofHexStr 32 "5566_7788"
      exp_v3   := VVal.ofHexStr 32 "dead_beef"
      force_v3 := some (VVal.ofHexStr 32 "dead_beef") }
  else
    { v1       := VVal.ofHexStr 32 "1122_3344"
      v2       := VVal.ofHexStr 32 "5566_7788"
      exp_v3   := VVal.ofHexStr 32 "5566_7788"
      force_v3 := none }

/-- Testbench 过程块状态寄存器（对应 `idx / step_id`、`v1`、`v2`、`err_cnt` 及停机标志）。 -/
structure TBState where
  step_id  : Nat
  v1       : VVal .unsigned TOTAL_W
  v2       : VVal .unsigned TOTAL_W
  exp_v3   : VVal .unsigned TOTAL_W
  force_v3 : Option (VVal .unsigned TOTAL_W)
  err_cnt  : integer
  halted   : Bool
  deriving DecidableEq, Repr, Inhabited

/-- `t = 0` 时刻进入第 0 次 `run_and_check` 并在首个 `@(posedge clk)` 处等待采样的初始状态。 -/
def tbInit : TBState :=
  let p0 := planAt 0
  { step_id  := 0
    v1       := p0.v1
    v2       := p0.v2
    exp_v3   := p0.exp_v3
    force_v3 := p0.force_v3
    err_cnt  := 0
    halted   := false }

/-- 被测模块 `u_dut` 例化并与 Testbench `force / release` 组合：
    给定逐拍驱动流 `raw : Nat → StepPlan`，返回第 `t` 拍经 `withForce` 决议后的观测线网 `v3 t`。 -/
def dutObservedV3 (raw : Nat → StepPlan) (t : Nat) : VVal .unsigned TOTAL_W :=
  let dutOut :=
    Module.instantiate "u_dut" (MinVecMaxMerge.rtl { N := N, ELEM_W := ELEM_W }) {
      v1 := fun k => (raw k).v1
      v2 := fun k => (raw k).v2
    }
  let v3_forced : wire TOTAL_W :=
    withForce (fun k => (raw k).force_v3) dutOut.v3
  v3_forced t

/-- 在每个 `@(posedge clk)` 采样点推进 `run_and_check` 行为任务并准备下一步激励。 -/
def tbStep (_t : Nat) (st : TBState) (obs_v3 : VVal .unsigned TOTAL_W) : TBState :=
  if st.halted || st.step_id ≥ TOTAL_STEPS then
    { st with halted := true }
  else
    -- 对照 `if (v3 !== exp_v3) begin err_cnt = err_cnt + 1; $stop; end`
    let mismatch : Bool := (obs_v3 !==ᵥ st.exp_v3).isSimTrue
    let err_next : integer := if mismatch then st.err_cnt + 1 else st.err_cnt
    let next_id := st.step_id + 1
    if mismatch || next_id ≥ TOTAL_STEPS then
      { st with step_id := next_id, err_cnt := err_next, halted := true }
    else
      let pn := planAt next_id
      { step_id  := next_id
        v1       := pn.v1
        v2       := pn.v2
        exp_v3   := pn.exp_v3
        force_v3 := pn.force_v3
        err_cnt  := err_next
        halted   := false }

/-- 通过 `Verilog05.NonSynth.runClosedLoopTB` 将行为级 Testbench 与可综合 DUT 闭环组合（纯原始结构递归，无 `partial`）。 -/
def tb_states : Signal TBState :=
  runClosedLoopTB
    tbInit
    (fun st => { v1 := st.v1, v2 := st.v2, exp_v3 := st.exp_v3, force_v3 := st.force_v3 })
    dutObservedV3
    tbStep

/-- Testbench 每一拍在线网 `v3` 上实际观测到的四态波形流。 -/
def tb_v3 : wire TOTAL_W :=
  fun t =>
    dutObservedV3
      (fun k =>
        let s := tb_states k
        { v1 := s.v1, v2 := s.v2, exp_v3 := s.exp_v3, force_v3 := s.force_v3 })
      t

/-- 汇聚 `$dumpfile`/`$dumpvars`、`task run_and_check` 内的 `$display`/`$stop` 以及尾拍总结 `$display`/`$finish` 的系统事件流。 -/
def tb_trace : SysTrace :=
  let dumpHdr : SysTrace :=
    SysTrace.append
      (sys_dumpfile "/tmp/tb_min_vec_max_merge.vcd")
      (sys_dumpvars 0 "tb_min_vec_max_merge")
  let bodyTrace : SysTrace := fun t =>
    let st := tb_states t
    if st.halted || st.step_id ≥ TOTAL_STEPS then
      []
    else
      let obs := tb_v3 t
      let stepV : integer := VVal.ofInt 32 .signed (Int.ofNat st.step_id)
      let logEv : SysEvent :=
        .display s!"[t={(sim_time t).fmtDec}] step#{stepV.fmtDec} | v1={st.v1.fmtHex} v2={st.v2.fmtHex} -> v3={obs.fmtHex} (exp={st.exp_v3.fmtHex})"
      let mismatch : Bool := (obs !==ᵥ st.exp_v3).isSimTrue
      if mismatch then
        let errEv : SysEvent :=
          .display s!"ERROR: mismatch at step#{stepV.fmtDec} (got={obs.fmtHex}, exp={st.exp_v3.fmtHex})"
        [logEv, errEv, .stop s!"tb_min_vec_max_merge:step#{st.step_id}"]
      else if st.step_id + 1 == TOTAL_STEPS then
        [logEv,
         .display s!"PASS: all 8 finite-vector checks passed (err_cnt={st.err_cnt.fmtDec}).",
         .finish 0 "tb_min_vec_max_merge:94"]
      else
        [logEv]
  SysTrace.append dumpHdr bodyTrace

/-! ### 3. 效果 A：纯函数控制台输出与 `iverilog -g2005` 100% 逐字符互锁校验 -/

/-- `iverilog -g2005` 运行 `tb_min_vec_max_merge.v` 产出的黄金控制台日志文本。 -/
def expected_iverilog_console : String :=
"[t=5] step#0 | v1=10503080 v2=2040307f -> v3=20503080 (exp=20503080)
[t=15] step#1 | v1=ff007f01 v2=00ff8002 -> v3=ffff8002 (exp=ffff8002)
[t=25] step#2 | v1=12345678 v2=12345678 -> v3=12345678 (exp=12345678)
[t=35] step#3 | v1=00000000 v2=ffffffff -> v3=ffffffff (exp=ffffffff)
[t=45] step#4 | v1=2040307f v2=10503080 -> v3=20503080 (exp=20503080)
[t=55] step#5 | v1=10xx3080 v2=2040307f -> v3=20xx3080 (exp=20xx3080)
[t=65] step#6 | v1=11223344 v2=55667788 -> v3=deadbeef (exp=deadbeef)
[t=75] step#7 | v1=11223344 v2=55667788 -> v3=55667788 (exp=55667788)
PASS: all 8 finite-vector checks passed (err_cnt=0).
"

-- 验证微拍时钟发生器精确在 t = 4→5ns, 14→15ns, 24→25ns 产生上升沿
#guard isTickPosedge clk 4 == true && isTickPosedge clk 9 == false && isTickPosedge clk 14 == true

-- 验证 Lean 渲染出的控制台日志与 iverilog 黄金输出逐字符完全一致（含四态 `20xx3080` 与 `force/release` 恢复）
#guard SysTrace.renderConsole 16 tb_trace == expected_iverilog_console

/-! ### 4. 效果 B：Lean 4 纯内核（`C3` 级，零外部公理）有限向量形式化验证定理 -/

set_option maxRecDepth 4096 in
/-- 【有限向量安全定理 1】在整个 Testbench 生命周期（全部 8 步，含 `$readmemh` 四态 `'bx` 向量与 `force/release` 测试）内，
    `!==` 失配断言 `$stop` 永远不会触发（`stopFlag t = 0`）。
    注：仅靠 Lean 4 内核可计算归约 `by decide` 自动证毕，无需任何手工引理！ -/
theorem tb_no_stop_triggered :
    ∀ (t : Nat), t < TOTAL_STEPS → tb_trace.stopFlag t = 0 := by
  decide

set_option maxRecDepth 4096 in
/-- 【有限向量完备收官定理 2】Testbench 在第 7 步正常触发 `$finish`，且累计错误计数器 `err_cnt` 严格为 `0`。 -/
theorem tb_finishes_with_zero_errors :
    tb_trace.finishFlag (TOTAL_STEPS - 1) = 1 ∧
    (tb_states TOTAL_STEPS).err_cnt = 0 := by
  decide

/-! ### 5. 效果 C：Lean 相比传统 Verilog 仿真器独有的“半符号化 Testbench 向量扩展” -/

/-- 【半符号化向量升维定理】
    在传统 `iverilog` 中，`vec#5`（`10_xx_30_80` vs `20_40_30_7f`）只能测试 `'bx` 未知态的传播隔离；
    而在 Lean 翻译后的 Testbench 中，我们可以固定第 3、1、0 通道的测试台向量不变，将第 2 通道替换为**任意二值符号字节 `x y : BitVec 8`**，
    一行 `v05_decide` 即可一次性穷尽验证该局部通道上的全部 $2^{16} = 65536$ 组向量！ -/
theorem tb_vec0_symbolic_lane2_sweep (x y : BitVec 8) :
    let v1_sym : VVal .unsigned 32 :=
      (0x10 : VVal .unsigned 8) ++ (VVal.ofBV x : VVal .unsigned 8) ++
      (0x30 : VVal .unsigned 8) ++ (0x80 : VVal .unsigned 8)
    let v2_sym : VVal .unsigned 32 :=
      (0x20 : VVal .unsigned 8) ++ (VVal.ofBV y : VVal .unsigned 8) ++
      (0x30 : VVal .unsigned 8) ++ (0x7f : VVal .unsigned 8)
    let out := MinVecMaxMerge.rtl { N := 4, ELEM_W := 8 } {
      v1 := Signal.const v1_sym
      v2 := Signal.const v2_sym
    }
    let exp_lane2 : BitVec 8 := if y.ule x then x else y
    (out.v3 0)⟦31 : 24⟧ = (0x20 : VVal .unsigned 8) ∧
    (out.v3 0)⟦23 : 16⟧ = (VVal.ofBV exp_lane2 : VVal .unsigned 8) ∧
    (out.v3 0)⟦15 : 8⟧  = (0x30 : VVal .unsigned 8) ∧
    (out.v3 0)⟦7  : 0⟧  = (0x80 : VVal .unsigned 8) := by
  dsimp only [MinVecMaxMerge.rtl, MinVecMaxMerge.elem_max]
  simp only [assign, Signal.const, generateFold, generateFoldAux]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> v05_decide

end TbMinVecMaxMerge
