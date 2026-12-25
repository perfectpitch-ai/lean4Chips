/-
  ServBufreg_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/serv_bufreg.v` 模块头部声明。
-/
import Verilog05.Prelude

open Verilog05

namespace ServBufreg

/-- 模块构造参数束（对应 `parameter [0:0] MDU = 0, parameter W = 1`）。 -/
structure Params where
  MDU : VVal .unsigned 1 := 0
  W   : parameter := 1

/-- 模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  i_cnt0           : wire 1
  i_cnt1           : wire 1
  i_cnt_done       : wire 1
  i_en             : wire 1
  i_init           : wire 1
  i_mdu_op         : wire 1
  i_rs1_en         : wire 1
  i_imm_en         : wire 1
  i_clr_lsb        : wire 1
  i_shift_op       : wire 1
  i_right_shift_op : wire 1
  i_shamt          : wire 3
  i_sh_signed      : wire 1
  i_rs1            : wire p.W
  i_imm            : wire p.W

/-- 模块输出端口束。 -/
structure OutputPorts (p : Params := {}) where
  o_lsb      : wire 2
  o_q        : wire p.W
  o_dbus_adr : wire 32
  o_ext_rs1  : wire 32

end ServBufreg
