/-
  SyntaxTests.Ns03TbForceAndTask
  对应 `cases/nonsynth/verilog/ns03_tb_force_and_task.v` 的完整不可综合闭环 Testbench 与故障注入建模：

  覆盖语法特性：
  1. `forever #5 clk = ~clk` 亚周期微拍时钟发生器 `clockGen` 与微拍上升沿采样 `isTickPosedge` / `always_tick_posedge`；
  2. 含多拍 `@(posedge clk)`、`while (!req_ready) @(posedge clk)`、`wait (ack_done == 1'b1)` 的行为级 `task send_req`
     与被测握手累加器 `Module` 的**全因果闭环连接**（基于 `runClosedLoopTB`，100% 通过内核停机检查）；
  3. `force u_dut.fault_line = 1'b1; ... release u_dut.fault_line;` 过程连续强制覆写故障注入与恢复；
  4. `$dumpfile`/`$dumpvars`、`$strobe` 拍末采样与 `$finish` 仿真终止，控制台输出与 `iverilog -g2005` 逐行互锁校验。
-/
import Verilog05.NonSynth

namespace SyntaxTests

open Verilog05

/-! ### 1. 被测握手累加器模块 `ns03_handshake_dut`（预留可选 `force` 故障注入钩子） -/

structure Ns03DutIn where
  rst       : wire 1
  req_valid : wire 1
  req_data  : wire 8

structure Ns03DutOut where
  req_ready : wire 1
  ack_done  : reg 1
  acc       : reg 8
  err_flag  : wire 1

/-- 单拍内部寄存器元组：`(busy, pending_data, acc, ack_done)`。 -/
abbrev Ns03DutRegs : Type :=
  VVal .unsigned 1 × VVal .unsigned 8 × VVal .unsigned 8 × VVal .unsigned 1

/-- `ns03_handshake_dut` 模型：`faultForce` 默认恒为 `none`（无故障注入时零开销透传 `1'b0`），
    当 Testbench 执行 `force u_dut.fault_line = 1'b1` 时传入对应的 `Option` 覆写流。 -/
def ns03_handshake_dut
    (faultForce : Signal (Option (VVal .unsigned 1)) := fun _ => none) :
    Module Ns03DutIn Ns03DutOut :=
  Module.mk fun inp =>
    -- 对照 `wire fault_line = 1'b0;` 及 Testbench `force` / `release`
    let fault_line : wire 1 := withForce faultForce (0 : wire 1)
    let err_flag   : wire 1 := assign fault_line
    let regs : Signal Ns03DutRegs := always_posedge fun t (busy, pend, acc_q, _ack_q) =>
      vif (inp.rst t)
        (0, 0, 0, 0)
        (vif (VVal.lnot busy)
          (vif (inp.req_valid t) (1, inp.req_data t, acc_q, 0) (0, pend, acc_q, 0))
          (0, pend, vif (err_flag t) (acc_q ^^^ (0xff : VVal .unsigned 8)) (acc_q + pend), 1))
    let busy      : reg 1 := fun t => (regs t).1
    let acc       : reg 8 := fun t => (regs t).2.2.1
    let ack_done  : reg 1 := fun t => (regs t).2.2.2
    let req_ready : wire 1 := assign fun t => (!ᵥ (busy t)) &&ᵥ (!ᵥ (inp.rst t))
    { req_ready := req_ready, ack_done := ack_done, acc := acc, err_flag := err_flag }

/-! ### 2. 亚周期微拍时钟发生器（`forever #5 clk = ~clk`）检验 -/

#guard
  let clk := clockGen 5 false
  -- `clk` 在 tick 0..4 为 0，5..9 为 1，10..14 为 0；故上升沿精确出现在 tick 4 (4->5), 14 (14->15), 24 (24->25)
  isTickPosedge clk 4 == true &&
  isTickPosedge clk 5 == false &&
  isTickPosedge clk 14 == true &&
  isTickPosedge clk 24 == true

/-! ### 3. 闭环反应式 Testbench（`task send_req` + `wait` + `force/release` + `$strobe` + `$finish`） -/

/-- Testbench 过程激励与 `task send_req` 展开后的控制阶段枚举。 -/
inductive Ns03TbPhase : Type where
  | resetHold                          -- 第 0 拍保持 `rst = 1`
  | txSend      (idx : Nat) (d : BitVec 8) -- `task send_req`: 拉高 `req_valid` 等待 `req_ready` 握手成功
  | txWaitAck   (idx : Nat)            -- `wait (ack_done == 1'b1)` 并触发 `$strobe`
  | txGap       (idx : Nat)            -- `send_req` 末尾 `@(posedge clk); #1;` 间隔拍
  | faultReq                           -- 第 3 笔事务：发起请求 `0x01`
  | faultForce                         -- 激活 `force u_dut.fault_line = 1'b1` 持续 1 个计算拍
  | doneSummary                        -- `release` 后汇总打印并 `$finish`
  | finished
  deriving DecidableEq, Repr, Inhabited

/-- 每一拍由 Testbench 同步施加给 DUT 的输入快照（包含 `force` 控制状态）。 -/
structure Ns03RawStim where
  rst       : VVal .unsigned 1
  req_valid : VVal .unsigned 1
  req_data  : VVal .unsigned 8
  forceLine : Option (VVal .unsigned 1)
  deriving Inhabited

/-- DUT 在每一拍反馈给 Testbench 的输出快照。 -/
structure Ns03RawResp where
  req_ready : VVal .unsigned 1
  ack_done  : VVal .unsigned 1
  acc       : VVal .unsigned 8
  err_flag  : VVal .unsigned 1

def ns03TbDrive : Ns03TbPhase → Ns03RawStim
  | .resetHold    => { rst := 1, req_valid := 0, req_data := 0x00, forceLine := none }
  | .txSend _ d   => { rst := 0, req_valid := 1, req_data := VVal.ofBV d, forceLine := none }
  | .txWaitAck _  => { rst := 0, req_valid := 0, req_data := 0x00, forceLine := none }
  | .txGap _      => { rst := 0, req_valid := 0, req_data := 0x00, forceLine := none }
  | .faultReq     => { rst := 0, req_valid := 1, req_data := 0x01, forceLine := none }
  | .faultForce   => { rst := 0, req_valid := 0, req_data := 0x00, forceLine := some 1 }
  | .doneSummary  => { rst := 0, req_valid := 0, req_data := 0x00, forceLine := none }
  | .finished     => { rst := 0, req_valid := 0, req_data := 0x00, forceLine := none }

def ns03DutEvalAt (rawIn : Nat → Ns03RawStim) (t : Nat) : Ns03RawResp :=
  let dut := ns03_handshake_dut (fun k => (rawIn k).forceLine)
  let out := dut {
    rst       := fun k => (rawIn k).rst
    req_valid := fun k => (rawIn k).req_valid
    req_data  := fun k => (rawIn k).req_data
  }
  { req_ready := out.req_ready t
    ack_done  := out.ack_done t
    acc       := out.acc t
    err_flag  := out.err_flag t }

def ns03NextTxAfterGap : Nat → Ns03TbPhase
  | 1 => .txSend 2 0x25#8
  | 2 => .faultReq
  | _ => .doneSummary

def ns03TbStep (_t : Nat) (ph : Ns03TbPhase) (resp : Ns03RawResp) : Ns03TbPhase :=
  match ph with
  | .resetHold => .txSend 1 0x10#8
  | .txSend idx d =>
    -- 对照 `while (!req_ready) @(posedge clk);`：仅当 `req_ready == 1` 时请求被接收，进入等待 `ack_done`
    if resp.req_ready.isSimTrue then .txWaitAck idx else .txSend idx d
  | .txWaitAck idx =>
    -- 该拍结束（下一拍初）计算完成，`ack_done` 拉高并输出 `$strobe`，随后执行末尾 `@(posedge clk)` 推进
    .txGap idx
  | .txGap idx =>
    ns03NextTxAfterGap idx
  | .faultReq =>
    if resp.req_ready.isSimTrue then .faultForce else .faultReq
  | .faultForce =>
    -- 经历 1 个强制覆写计算拍后立即 `release u_dut.fault_line` 并进入恢复验证事务 `send_req(8'h05)`
    .txSend 3 0x05#8
  | .doneSummary => .finished
  | .finished    => .finished

/-- 运行 `runClosedLoopTB` 获得完整的闭环 Testbench 状态轨迹、DUT 响应与控制台事件流。 -/
def ns03ClosedLoopPhases : Signal Ns03TbPhase :=
  runClosedLoopTB .resetHold ns03TbDrive ns03DutEvalAt ns03TbStep

def ns03ClosedLoopRawIn : Nat → Ns03RawStim :=
  fun t => ns03TbDrive (ns03ClosedLoopPhases t)

def ns03ClosedLoopOut : Ns03DutOut :=
  (ns03_handshake_dut (fun t => (ns03ClosedLoopRawIn t).forceLine)) {
    rst       := fun t => (ns03ClosedLoopRawIn t).rst
    req_valid := fun t => (ns03ClosedLoopRawIn t).req_valid
    req_data  := fun t => (ns03ClosedLoopRawIn t).req_data
  }

/-- 闭环 Testbench 的系统调用事件流（包含 `$dumpfile`/`$dumpvars`、`$strobe`、`$display` 与 `$finish`）：
    严格遵循 IEEE 1364-2005 第 11.4 节 Postponed 区语义——在第 `t` 拍末尾（时间 `tm t`）执行的 `$strobe`
    观测到的是当拍 NBA 非阻塞赋值已经更新后的新寄存器值 `acc (t + 1)` 以及当拍线网状态 `err_flag t`！ -/
def ns03ClosedLoopTrace : SysTrace :=
  let tm := sys_time 10 5
  let isNormalAck : wire 1 := fun t =>
    match ns03ClosedLoopPhases t with
    | .txWaitAck _ => 1
    | _            => 0
  let isForcedAck : wire 1 := fun t =>
    if ns03ClosedLoopPhases t == .faultForce then 1 else 0
  let isDone : wire 1 := fun t =>
    if ns03ClosedLoopPhases t == .doneSummary then 1 else 0
  SysTrace.merge [
    sys_dumpfile "ns03_sim.vcd",
    sys_dumpvars 0 "ns03_tb_force_and_task",
    sys_strobe_if isNormalAck (fun t =>
      s!"[NS03 t={(tm t).fmtDec}] ACK acc={(ns03ClosedLoopOut.acc (t + 1)).fmtHex} err={(ns03ClosedLoopOut.err_flag t).fmtBin}"),
    sys_strobe_if isForcedAck (fun t =>
      s!"[NS03 t={(tm t).fmtDec}] FORCED_ACK acc={(ns03ClosedLoopOut.acc (t + 1)).fmtHex} err={(ns03ClosedLoopOut.err_flag t).fmtBin}"),
    sys_display_if isDone (fun t =>
      s!"[NS03 DONE t={(tm (t - 1)).vec.val.toNat + 1}] final_acc={(ns03ClosedLoopOut.acc t).fmtHex} err_after_release={(ns03ClosedLoopOut.err_flag t).fmtBin}"),
    sys_finish_if isDone 0 "ns03_tb_force_and_task.v:123"
  ]

#guard
  let expectedNs03 :=
    "[NS03 t=25] ACK acc=10 err=0\n" ++
    "[NS03 t=55] ACK acc=35 err=0\n" ++
    "[NS03 t=85] FORCED_ACK acc=ca err=1\n" ++
    "[NS03 t=105] ACK acc=cf err=0\n" ++
    "[NS03 DONE t=116] final_acc=cf err_after_release=0\n"
  SysTrace.renderConsole 15 ns03ClosedLoopTrace == expectedNs03 &&
  ns03ClosedLoopTrace.finishFlag 12 == 1

#eval SysTrace.renderConsole 15 ns03ClosedLoopTrace

end SyntaxTests
