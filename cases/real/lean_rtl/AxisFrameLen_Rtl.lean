/-
  AxisFrameLen_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/axis_frame_len.v`：AXI4-Stream 数据帧字节长度在线统计器。
-/
import AxisFrameLen_Ports

open Verilog05

namespace AxisFrameLen

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  Module.mk fun inp =>
    let evalComb (t : Nat) (fl_cur : VVal .unsigned p.LEN_WIDTH) (flv_cur : VVal .unsigned 1) :
        VVal .unsigned p.LEN_WIDTH × VVal .unsigned 1 :=
      let fl_next0  : VVal .unsigned p.LEN_WIDTH := fl_cur
      let flv_next0 : VVal .unsigned 1           := 0
      let fl_next1  : VVal .unsigned p.LEN_WIDTH :=
        flv_cur ?ᵥ (0 : VVal .unsigned p.LEN_WIDTH) : fl_next0
      let beat_fire : VVal .unsigned 1 := (inp.monitor_axis_tready t) &&ᵥ (inp.monitor_axis_tvalid t)
      let flv_on_fire : VVal .unsigned 1 :=
        (inp.monitor_axis_tlast t) ?ᵥ (1 : VVal .unsigned 1) : flv_next0
      let kw_int   : integer := VVal.ofInt 32 .signed (Int.ofNat p.KEEP_WIDTH)
      let all_ones : VVal .unsigned p.KEEP_WIDTH := VVal.allOnes p.KEEP_WIDTH .unsigned
      let bit_cnt  : integer :=
        vfor (p.KEEP_WIDTH + 1) (0 : integer) fun (i : integer) (acc : integer) =>
          let mask : VVal .unsigned p.KEEP_WIDTH := all_ones >>ᵥ (kw_int - i)
          ((inp.monitor_axis_tkeep t) ==ᵥ mask) ?ᵥ i : acc
      let fl_on_fire : VVal .unsigned p.LEN_WIDTH :=
        generateIf p.KEEP_ENABLE
          (VVal.assignTo p.LEN_WIDTH .unsigned (VVal.addCtx fl_next1 bit_cnt 32))
          (fl_next1 + (1 : VVal .unsigned p.LEN_WIDTH))
      vif beat_fire (fl_on_fire, flv_on_fire) (fl_next1, flv_next0)

    let seq_regs : Signal (VVal .unsigned p.LEN_WIDTH × VVal .unsigned 1) :=
      always_posedge
        (fun t (fl_prev, flv_prev) =>
          let (fl_nxt, flv_nxt) := evalComb t fl_prev flv_prev
          ( (inp.rst t) ?ᵥ (0 : VVal .unsigned p.LEN_WIDTH) : fl_nxt,
            (inp.rst t) ?ᵥ (0 : VVal .unsigned 1)           : flv_nxt ))
        (0, 0)

    let frame_len_reg       : reg p.LEN_WIDTH := fun t => (seq_regs t).1
    let frame_len_valid_reg : reg 1           := fun t => (seq_regs t).2

    let comb_pair := always_star (fun t => evalComb t (frame_len_reg t) (frame_len_valid_reg t))
    let _frame_len_next       : reg p.LEN_WIDTH := fun t => (comb_pair t).1
    let _frame_len_valid_next : reg 1           := fun t => (comb_pair t).2

    let frame_len       : wire p.LEN_WIDTH := assign frame_len_reg
    let frame_len_valid : wire 1           := assign frame_len_valid_reg
    { frame_len, frame_len_valid }

end AxisFrameLen
