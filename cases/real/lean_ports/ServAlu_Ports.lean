/-
  ServAlu_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/serv_alu.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace ServAlu

/-- 模块构造参数束（对应 `parameter W = 1`）。 -/
structure Params where
  W : parameter := 1

/-- 模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  i_en      : wire 1
  i_cnt0    : wire 1
  i_sub     : wire 1
  i_bool_op : wire 2
  i_cmp_eq  : wire 1
  i_cmp_sig : wire 1
  i_rd_sel  : wire 3
  i_rs1     : wire p.W
  i_op_b    : wire p.W
  i_buf     : wire p.W

/-- 模块输出端口束。 -/
structure OutputPorts (p : Params := {}) where
  o_cmp : wire 1
  o_rd  : wire p.W

end ServAlu
