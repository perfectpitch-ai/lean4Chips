/-
  ModuleCases.ServAlu
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 3：
  对照 `cases/verilog/serv_alu.v`（并验证与 `GoldenCases.ServAlu` 的无限周期全轨迹等价性）。

  自顶向下调用链核验：
  - 顶层：`def serv_alu (W : parameter := 1) : Module (AluIn W) (AluOut W)`；
  - 端口层：`AluIn W` 与 `AluOut W` 的每个端口均为原名 `wire` 信号；
  - 内部信号与逻辑层：
    • `always_posedge` 驱动寄存器对 `(cmp_r : reg 1, add_cy_r : reg W)`；
    • 全部内部线网（`rs1_sx`, `op_b_sx`, `add_b`, `add_cy`, `result_add`, `result_lt`, `result_eq`, `result_bool`, `result_slt`）
      与输出线网（`o_cmp`, `o_rd`）均显式通过第 3 层 `assign` 构造为第 2 层 `wire` 信号！
-/
import Verilog05.Prelude
import GoldenCases.ServAlu

open Verilog05

namespace ModuleCases.ServAlu

/-! ### 1. 原名信号级参数化端口定义 -/

structure AluIn (W : parameter := 1) where
  i_en      : wire 1
  i_cnt0    : wire 1
  i_sub     : wire 1
  i_bool_op : wire 2
  i_cmp_eq  : wire 1
  i_cmp_sig : wire 1
  i_rd_sel  : wire 3
  i_rs1     : wire W
  i_op_b    : wire W
  i_buf     : wire W

structure AluOut (W : parameter := 1) where
  o_cmp : wire 1
  o_rd  : wire W

/-! ### 2. 以 `Module` 顶层实例化的 `serv_alu` RTL 实现 -/

/-- `serv_alu` 加减与比较组合求值核（同时供 `always_posedge` 与 `assign` 线网共享）。 -/
@[simp] def aluEvalAddAndCmp (W : parameter) (inp : AluIn W) (t : Nat)
    (cmp_v : VVal .unsigned 1) (cy_v : VVal .unsigned W) :=
  let B : localparam := W - 1
  let rs1_sx    : VVal .unsigned 1 := (inp.i_rs1 t)⟦B⟧ &&& (inp.i_cmp_sig t)
  let op_b_sx   : VVal .unsigned 1 := (inp.i_op_b t)⟦B⟧ &&& (inp.i_cmp_sig t)
  let add_b     : VVal .unsigned W := (inp.i_op_b t) ^^^ repBit W (inp.i_sub t)
  let sum_ext   : VVal .unsigned (1 + W) := VVal.add3Ctx (inp.i_rs1 t) add_b cy_v (1 + W)
  let (add_cy, result_add) := VVal.splitHiLo 1 W sum_ext
  let result_lt : VVal .unsigned 1 := rs1_sx + (~~~op_b_sx) + add_cy
  let result_eq : VVal .unsigned 1 := (!ᵥ (|ᵥ result_add)) &&& (cmp_v ||| (inp.i_cnt0 t))
  let o_cmp     : VVal .unsigned 1 := (inp.i_cmp_eq t) ?ᵥ result_eq : result_lt
  (add_cy, result_add, o_cmp)

/-- `serv_alu` 时序寄存器单拍推进核（供 `always_posedge` 调用）。 -/
@[simp] def aluSeqNext (W : parameter) (inp : AluIn W) (t : Nat)
    (prev : VVal .unsigned 1 × VVal .unsigned W) : VVal .unsigned 1 × VVal .unsigned W :=
  let (add_cy_t, _, o_cmp_t) := aluEvalAddAndCmp W inp t prev.1 prev.2
  let cy_bit0     : VVal .unsigned 1 := (inp.i_en t) ?ᵥ add_cy_t : (inp.i_sub t)
  let next_add_cy : VVal .unsigned W := VVal.updateBit 0 (0 : VVal .unsigned W) cy_bit0
  let next_cmp_r  : VVal .unsigned 1 := (inp.i_en t) ?ᵥ o_cmp_t : prev.1
  (next_cmp_r, next_add_cy)

def serv_alu (W : parameter := 1) : Module (AluIn W) (AluOut W) :=
  Module.mk fun inp =>
    -- [Seq] 对照 `always @(posedge clk)` 驱动 `(cmp_r, add_cy_r)`
    let seq_regs : Signal (VVal .unsigned 1 × VVal .unsigned W) :=
      always_posedge (aluSeqNext W inp)

    let cmp_r    : reg 1 := fun t => (seq_regs t).1
    let add_cy_r : reg W := fun t => (seq_regs t).2

    -- [Comb Wires] 全部显式调用第 3 层 `assign` 构造第 2 层 `wire` 信号，与原 Verilog 逐行对应：
    let result_add : wire W :=
      assign (fun t => (aluEvalAddAndCmp W inp t (cmp_r t) (add_cy_r t)).2.1)
    let o_cmp : wire 1 :=
      assign (fun t => (aluEvalAddAndCmp W inp t (cmp_r t) (add_cy_r t)).2.2)

    -- 对照: wire [B:0] result_bool = ((i_rs1 ^ i_op_b) & ~{W{i_bool_op[0]}}) | ({W{i_bool_op[1]}} & i_op_b & i_rs1);
    let result_bool : wire W :=
      assign fun t =>
        (((inp.i_rs1 t) ^^^ (inp.i_op_b t)) &&& (~~~(repBit W ((inp.i_bool_op t)⟦0⟧)))) |||
        ((repBit W ((inp.i_bool_op t)⟦1⟧)) &&& (inp.i_op_b t) &&& (inp.i_rs1 t))

    -- 对照: assign result_slt[0] = cmp_r & i_cnt0; generate if (W > 1) assign result_slt[B:1] = 0;
    let result_slt : wire W :=
      assign (fun t => cmp_r t &&& inp.i_cnt0 t) W .unsigned

    -- 对照: assign o_rd = i_buf | ({W{i_rd_sel[0]}} & result_add) | ({W{i_rd_sel[1]}} & result_slt) | ({W{i_rd_sel[2]}} & result_bool);
    let o_rd : wire W :=
      assign fun t =>
        (inp.i_buf t) |||
        (repBit W ((inp.i_rd_sel t)⟦0⟧) &&& (result_add t)) |||
        (repBit W ((inp.i_rd_sel t)⟦1⟧) &&& (result_slt t)) |||
        (repBit W ((inp.i_rd_sel t)⟦2⟧) &&& (result_bool t))

    { o_cmp, o_rd }

/-! ### 3. 基于 `Module` 端口信号流的形式化规格证明与 Golden 全轨迹等价证明（零 `sorry`） -/

/-- 定理 1（任意周期 `t` 布尔运算通道完备性，`W = 4`）：
    通过 `Module.instantiate` 例化 `serv_alu 4` 后，在任意周期 `t`，当 `i_rd_sel t = 3'b100` 且 `i_buf t = 0` 时，
    输出线网 `u.o_rd t` 对全部 4 种 `i_bool_op` 精确输出 XOR / ZERO / OR / AND！ -/
theorem serv_alu_mod_w4_bool_spec (inp : AluIn 4) (t : Nat)
    (h_sel : inp.i_rd_sel t = 0b100)
    (h_buf : inp.i_buf t = 0)
    (h_rs1 : (inp.i_rs1 t).isTwoState = true)
    (h_opb : (inp.i_op_b t).isTwoState = true) :
    let u := Module.instantiate "u_alu" (serv_alu 4) inp
    (inp.i_bool_op t = 0b00 → u.o_rd t = ((inp.i_rs1 t) ^^^ (inp.i_op_b t))) ∧
    (inp.i_bool_op t = 0b01 → u.o_rd t = 0) ∧
    (inp.i_bool_op t = 0b10 → u.o_rd t = ((inp.i_rs1 t) ||| (inp.i_op_b t))) ∧
    (inp.i_bool_op t = 0b11 → u.o_rd t = ((inp.i_rs1 t) &&& (inp.i_op_b t))) := by
  dsimp only
  simp only [Module.instantiate, serv_alu, assign, h_sel, h_buf]
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1 × VVal .unsigned 4) = st_t
  revert h_rs1 h_opb
  generalize inp.i_rs1 t     = a
  generalize inp.i_op_b t    = b
  generalize inp.i_bool_op t = bop
  generalize inp.i_cnt0 t    = cnt0
  generalize inp.i_sub t     = sub
  rcases st_t with ⟨⟨⟨cmv, cmx⟩⟩, ⟨⟨cyv, cyx⟩⟩⟩
  rcases a with ⟨⟨av, ax⟩⟩
  rcases b with ⟨⟨bv, bx⟩⟩
  intro h_rs1 h_opb
  refine ⟨?_, ?_, ?_, ?_⟩ <;> (intro hb; subst hb; v05_decide)

/-- 定理 2（跨周期黑盒时序属性 — 预装借位后执行相等/无符号/有符号比较，`W = 4`）：
    在任意周期 `t` 处于空闲预置拍（`i_en t = 0, i_sub t = 1`，自动将减法初始进位 `1` 预装入 `add_cy_r[0]`），
    则在第 `t + 1` 拍首拍比较（`i_cnt0 (t+1) = 1, i_sub (t+1) = 1`）时，输出线网 `u.o_cmp (t + 1)`：
    - 当 `i_cmp_eq = 1` 时精确判定 `rs1 == op_b`；
    - 当 `i_cmp_eq = 0, i_cmp_sig = 0` 时精确判定无符号小于 `BitVec.ult`；
    - 当 `i_cmp_eq = 0, i_cmp_sig = 1` 时精确判定有符号小于 `BitVec.slt`！ -/
theorem serv_alu_mod_w4_two_cycle_cmp_spec (inp : AluIn 4) (t : Nat)
    (h_en0  : inp.i_en t = 0)
    (h_sub0 : inp.i_sub t = 1)
    (h_c1   : inp.i_cnt0 (t + 1) = 1)
    (h_sub1 : inp.i_sub (t + 1) = 1)
    (h_rs1  : (inp.i_rs1 (t + 1)).isTwoState = true)
    (h_opb  : (inp.i_op_b (t + 1)).isTwoState = true) :
    let u := Module.instantiate "u_alu" (serv_alu 4) inp
    let a := (inp.i_rs1 (t + 1)).valOf
    let b := (inp.i_op_b (t + 1)).valOf
    (inp.i_cmp_eq (t + 1) = 1 → ((u.o_cmp (t + 1)).valOf == 1#1) = (a == b)) ∧
    (inp.i_cmp_eq (t + 1) = 0 → inp.i_cmp_sig (t + 1) = 0 → ((u.o_cmp (t + 1)).valOf == 1#1) = a.ult b) ∧
    (inp.i_cmp_eq (t + 1) = 0 → inp.i_cmp_sig (t + 1) = 1 → ((u.o_cmp (t + 1)).valOf == 1#1) = a.slt b) := by
  dsimp only [Module.instantiate, serv_alu, assign]
  simp only [always_posedge_succ]
  dsimp only [aluSeqNext, aluEvalAddAndCmp]
  rw [h_en0, h_sub0, h_c1, h_sub1]
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1 × VVal .unsigned 4) = st_t
  revert h_rs1 h_opb
  generalize inp.i_rs1 (t + 1)     = a1
  generalize inp.i_op_b (t + 1)    = b1
  generalize inp.i_cmp_eq (t + 1)  = ceq1
  generalize inp.i_cmp_sig (t + 1) = csig1
  rcases st_t with ⟨⟨⟨cmv, cmx⟩⟩, ⟨⟨cyv, cyx⟩⟩⟩
  rcases a1 with ⟨⟨av, ax⟩⟩
  rcases b1 with ⟨⟨bv, bx⟩⟩
  intro h_rs1 h_opb
  refine ⟨?_, ?_, ?_⟩
  · intro hceq; subst hceq; v05_decide
  · intro hceq hcsig; subst hceq; subst hcsig; v05_decide
  · intro hceq hcsig; subst hceq; subst hcsig; v05_decide

/-- 定理 3（与 `GoldenCases.ServAlu` 在任意切片宽度 `W` 与无限周期 `∀ t : Nat` 上的全轨迹严格等价）： -/
theorem serv_alu_equiv_golden (W : parameter)
    (s_in : Signal (GoldenCases.ServAlu.AluIn W)) :
    let inp : AluIn W :=
      { i_en      := fun t => (s_in t).i_en
        i_cnt0    := fun t => (s_in t).i_cnt0
        i_sub     := fun t => (s_in t).i_sub
        i_bool_op := fun t => (s_in t).i_bool_op
        i_cmp_eq  := fun t => (s_in t).i_cmp_eq
        i_cmp_sig := fun t => (s_in t).i_cmp_sig
        i_rd_sel  := fun t => (s_in t).i_rd_sel
        i_rs1     := fun t => (s_in t).i_rs1
        i_op_b    := fun t => (s_in t).i_op_b
        i_buf     := fun t => (s_in t).i_buf }
    let u := (serv_alu W).inst inp
    let g := (GoldenCases.ServAlu.serv_alu W).run s_in
    ∀ t : Nat,
      u.o_cmp t = (g t).o_cmp ∧
      u.o_rd t  = (g t).o_rd := by
  intro inp u g
  have h_st : ∀ t : Nat,
      let gst := (GoldenCases.ServAlu.serv_alu W).stateStream s_in t
      always_posedge (aluSeqNext W inp) HasInitX.initX t = (gst.cmp_r, gst.add_cy_r) := by
    intro t
    induction t with
    | zero => rfl
    | succ k ih =>
      simp only [always_posedge_succ, VModule.stateStream_succ]
      rw [ih]
      rfl
  intro t
  have h_t := h_st t
  dsimp only [u, g, serv_alu, GoldenCases.ServAlu.serv_alu, VModule.run, VModule.mkSeq, VModule.out]
  simp only [assign, VVal.assignTo_self]
  rw [h_t]
  exact ⟨rfl, rfl⟩

end ModuleCases.ServAlu
