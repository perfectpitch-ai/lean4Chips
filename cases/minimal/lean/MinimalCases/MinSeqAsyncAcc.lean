/-
  MinimalCases.MinSeqAsyncAcc
  极简异步复位时序验证模块 2：对照 `cases/minimal/verilog/min_seq_async_acc.v`。
  验证 `always_posedge_rstn`（`always @(posedge clk or negedge rst_n)`）多寄存器并发 NBA 更新、
  第 0 拍无需等待时钟沿的即时异步复位清零，以及运行中途异步复位脉冲的立即响应。
-/
import Verilog05.Prelude

open Verilog05

namespace MinimalCases.MinSeqAsyncAcc

structure Outputs where
  sample_q : reg 8
  acc_q    : reg 8
  valid_q  : reg

/-- 内部三寄存器并发 NBA 更新状态元组 `(sample_q, acc_q, valid_q)`。 -/
abbrev AccRegs : Type := VVal .unsigned 8 × VVal .unsigned 8 × VVal .unsigned 1

/-- 对照 Verilog 模块 `min_seq_async_acc`。 -/
def min_seq_async_acc
    (rst_n    : wire)
    (valid_in : wire)
    (data_in  : wire 8) : Outputs :=
  let rstState : AccRegs := (0, 0, 0)
  -- 对照: always @(posedge clk or negedge rst_n) begin if (!rst_n) ... else ... end
  let regs : Signal AccRegs :=
    always_posedge_rstn rst_n rstState fun t (prev_sample, prev_acc, _prev_valid) =>
      let next_valid : VVal .unsigned 1 := valid_in t
      let (next_sample, next_acc) :=
        vif (valid_in t)
          (data_in t, prev_acc + data_in t)
          (prev_sample, prev_acc)
      (next_sample, next_acc, next_valid)

  let sample_q : reg 8 := fun t => (regs t).1
  let acc_q    : reg 8 := fun t => (regs t).2.1
  let valid_q  : reg   := fun t => (regs t).2.2
  { sample_q, acc_q, valid_q }

/-! ### 1. 8 拍时序激励仿真（含第 0 拍异步复位、连续累加与第 5 拍中途异步复位清零） -/

def tb_rst_n    : wire   := Signal.ofList 1 [0, 1, 1, 1, 1, 0, 1, 1]
def tb_valid_in : wire   := Signal.ofList 0 [0, 1, 1, 0, 1, 1, 1, 0]
def tb_data_in  : wire 8 := Signal.ofList 0 [99, 10, 25, 50, 7, 88, 12, 0]

def tb_dut : Outputs := min_seq_async_acc tb_rst_n tb_valid_in tb_data_in

#eval IO.println <| Signal.renderWaveTable 8
  [ Signal.probe "rst_n"    tb_rst_n,
    Signal.probe "valid_in" tb_valid_in,
    Signal.probe "data_in"  tb_data_in,
    Signal.probe "sample_q" tb_dut.sample_q,
    Signal.probe "acc_q"    tb_dut.acc_q,
    Signal.probe "valid_q"  tb_dut.valid_q ]

/-! ### 2. 形式化定理验证 -/

/-- 定理：在**任意时钟周期 `t`（包含尚未发生首个时钟沿的 `t = 0` 以及任意 `t = k + 1`）**，
    只要低有效异步复位信号生效（`rst_n t = 0`），全部三个寄存器在当拍立即清零为确定态 `0`！ -/
theorem async_reset_immediate_clear
    (rst_n valid_in : wire) (data_in : wire 8) (t : Nat)
    (hrst : rst_n t = 0) :
    let dut := min_seq_async_acc rst_n valid_in data_in
    dut.sample_q t = 0 ∧ dut.acc_q t = 0 ∧ dut.valid_q t = 0 := by
  cases t with
  | zero =>
    simp [min_seq_async_acc, hrst, VVal.ext_iff, FourVec.ext_iff]
  | succ k =>
    simp [min_seq_async_acc, hrst, VVal.ext_iff, FourVec.ext_iff]

end MinimalCases.MinSeqAsyncAcc
