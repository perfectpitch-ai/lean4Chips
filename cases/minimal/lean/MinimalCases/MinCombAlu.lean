/-
  MinimalCases.MinCombAlu
  极简纯组合验证模块 1：对照 `cases/minimal/verilog/min_comb_alu.v`。
  验证 `parameter`、有符号 `wire` / `reg`、`always_star` + `vcase`、算术右移 `>>>` 以及连续赋值 `assign`。
-/
import Verilog05.Prelude

open Verilog05

namespace MinimalCases.MinCombAlu

/-- 模块端口输出束（保留与 Verilog 端口一致的 `reg` / `wire` 类型与命名）。 -/
structure Outputs (WIDTH : parameter := 8) where
  y         : reg WIDTH .signed
  zero_flag : wire
  lt_signed : wire

/-- 对照 Verilog 模块 `min_comb_alu` 的完整信号级组合逻辑定义。 -/
def min_comb_alu (WIDTH : parameter := 8)
    (op : wire 2)
    (a  : wire WIDTH .signed)
    (b  : wire WIDTH .signed) : Outputs WIDTH :=
  -- 对照: wire signed [WIDTH-1:0] sum  = a + b;
  let sum  : wire WIDTH .signed := assign (a + b) WIDTH .signed
  -- 对照: wire signed [WIDTH-1:0] diff = a - b;
  let diff : wire WIDTH .signed := assign (a - b) WIDTH .signed

  -- 对照: always @(*) case (op) ... endcase
  let y : reg WIDTH .signed :=
    always_star fun t =>
      vcase (op t)
        [ ((0 : VVal .unsigned 2), sum t),
          ((1 : VVal .unsigned 2), diff t),
          ((2 : VVal .unsigned 2), (a t) &&& (b t)) ]
        (VVal.ashr (a t) (1 : VVal .unsigned 1))

  -- 对照: assign zero_flag = (y == {WIDTH{1'b0}});
  let zero_flag : wire := assign (Signal.eq y (Signal.const (0 : VVal .unsigned WIDTH)))
  -- 对照: assign lt_signed = (a < b);
  let lt_signed : wire := assign (Signal.lt a b)

  { y, zero_flag, lt_signed }

/-! ### 1. 多拍测试激励仿真（含负数二补数运算、算术右移与 `'bx` 传播） -/

def tb_op : wire 2         := Signal.ofList 0 [0, 1, 2, 3, 0]
def tb_a  : wire 8 .signed := Signal.ofList 0
  [ VVal.ofInt 8 .signed (-20),
    VVal.ofInt 8 .signed 15,
    VVal.ofInt 8 .signed (-16),
    VVal.ofInt 8 .signed (-20),
    VVal.ofSBinStr 8 "000010x0" ]
def tb_b  : wire 8 .signed := Signal.ofList 0
  [ VVal.ofInt 8 .signed 20,
    VVal.ofInt 8 .signed 25,
    VVal.ofInt 8 .signed 15,
    VVal.ofInt 8 .signed 6,
    VVal.ofInt 8 .signed 1 ]

def tb_dut : Outputs 8 := min_comb_alu 8 tb_op tb_a tb_b

-- 打印 5 拍仿真波形表（稍后与 iverilog 仿真输出逐拍核对）
#eval IO.println <| Signal.renderWaveTable 5
  [ Signal.probe "op" tb_op,
    Signal.probe "a"  tb_a,
    Signal.probe "b"  tb_b,
    Signal.probe "y"  tb_dut.y,
    Signal.probe "zero_flag" tb_dut.zero_flag,
    Signal.probe "lt_signed" tb_dut.lt_signed ]

/-! ### 2. 形式化定理验证 -/

/-- 定理 1（加减逆运算恒等式）：在任意周期 `t`，若输入 `a t` 与 `b t` 均为确定二值有符号数，
    则先按 `op = 2'b00` 求和，再对 `b` 按 `op = 2'b01` 相减，精确还原 `a t`。 -/
theorem alu_add_sub_inverse
    (a b : wire 8 .signed) (t : Nat)
    (ha : (a t).isTwoState = true) (hb : (b t).isTwoState = true) :
    let outAdd := min_comb_alu 8 (Signal.const 0) a b
    let outSub := min_comb_alu 8 (Signal.const 1) outAdd.y b
    outSub.y t = a t := by
  dsimp only
  simp only [min_comb_alu, always_star, assign, Signal.const, Signal.add_apply, Signal.sub_apply]
  revert ha hb
  rcases a t with ⟨⟨av, ax⟩⟩
  rcases b t with ⟨⟨bv, bx⟩⟩
  intros ha hb
  simp [VVal.ext_iff, FourVec.ext_iff, BitVec.allOnes] at ha hb ⊢
  constructor <;> bv_decide

/-- 定理 2（有符号算术右移保持负号）：当 `op t = 2'b11` 且确定二值输入 `a t < 0` 时，
    `y t = a t >>> 1` 的结果在有符号意义下必然仍为负数（最高符号位保持为 `1`）。 -/
theorem alu_ashr_preserves_negative
    (op : wire 2) (a b : wire 8 .signed) (t : Nat)
    (hop : op t = 3)
    (ha  : (a t).isTwoState = true)
    (hneg : VVal.lt (a t) (0 : VVal .signed 8) = 1) :
    VVal.lt ((min_comb_alu 8 op a b).y t) (0 : VVal .signed 8) = 1 := by
  simp only [min_comb_alu, always_star, assign, hop]
  revert ha hneg
  rcases a t with ⟨⟨av, ax⟩⟩
  rcases b t with ⟨⟨bv, bx⟩⟩
  intros ha hneg
  simp [VVal.ext_iff, FourVec.ext_iff, BitVec.allOnes] at ha hneg ⊢
  bv_decide

end MinimalCases.MinCombAlu
