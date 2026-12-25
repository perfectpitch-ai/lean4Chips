/-
  ServCsr_Ports
  [Step 1: 翻译器自动生成 - 共享端口与参数契约基座]
  对照 `cases/real/rtl/serv_csr.v` 模块头部声明（精准保留 `output reg` 与 `output wire` 区分）。
-/
import Verilog05.Prelude

open Verilog05

namespace ServCsr

/-- 接口操作码常量（对应 `i_csr_source` 2-bit 编码）。 -/
def CSR_SOURCE_CSR : VVal .unsigned 2 := 0b00
def CSR_SOURCE_EXT : VVal .unsigned 2 := 0b01
def CSR_SOURCE_SET : VVal .unsigned 2 := 0b10
def CSR_SOURCE_CLR : VVal .unsigned 2 := 0b11

/-- 模块构造参数束（对应 `parameter RESET_STRATEGY = "MINI", parameter W = 1`）。 -/
structure Params where
  RESET_STRATEGY : parameter String := "MINI"
  W              : parameter := 1

/-- 模块输入端口束。 -/
structure InputPorts (p : Params := {}) where
  i_rst        : wire 1
  i_trig_irq   : wire 1
  i_en         : wire 1
  i_cnt0to3    : wire 1
  i_cnt3       : wire 1
  i_cnt7       : wire 1
  i_cnt11      : wire 1
  i_cnt12      : wire 1
  i_cnt_done   : wire 1
  i_mem_op     : wire 1
  i_mtip       : wire 1
  i_trap       : wire 1
  i_e_op       : wire 1
  i_ebreak     : wire 1
  i_mem_cmd    : wire 1
  i_mstatus_en : wire 1
  i_mie_en     : wire 1
  i_mcause_en  : wire 1
  i_csr_source : wire 2
  i_mret       : wire 1
  i_csr_d_sel  : wire 1
  i_rf_csr_out : wire p.W
  i_csr_imm    : wire p.W
  i_rs1        : wire p.W

/-- 模块输出端口束（`o_new_irq` 为 `output reg`，`o_csr_in` / `o_q` 为 `output wire`）。 -/
structure OutputPorts (p : Params := {}) where
  o_new_irq : reg 1
  o_csr_in  : wire p.W
  o_q       : wire p.W

end ServCsr
