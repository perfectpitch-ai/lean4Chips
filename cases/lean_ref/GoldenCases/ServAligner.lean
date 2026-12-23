/-
  GoldenCases.ServAligner
  第 0 阶段黄金测例 2：对照开源模块 `cases/verilog/serv_aligner.v`（Olof Kindgren `SERV` RISC-V CPU，ISC）。
  核心语义覆盖：
  - 32 位 RISC-V 压缩指令（16-bit 半字边界非对齐取指）跨字拼接器；
  - 混合复位/未复位寄存器：未复位数据缓冲 `reg [15:0] lower_hw`（初态 `'bx`）+ 同步复位控制标志 `reg ctrl_misal`；
  - 形式化验证定理：
    1. 32 位对齐取指直通规格（`adr[1] = 0, ctrl_misal = 0`）：零开销单拍直通 `wb_adr = adr`、`ibus_ack = wb_ack`、`ibus_rdt = wb_rdt`；
    2. 16 位非对齐两阶段跨字取指完整事务规格（`adr[1] = 1`）：
       - 第 1 阶段访问 `pc`，屏蔽核侧 `o_ibus_ack = 0`，将高半字 `w_lo[31:16]` 锁存至 `lower_hw` 并翻转 `ctrl_misal = 1`；
       - 第 2 阶段自动将访存地址偏置为 `pc + 4`，并在 `wb_ack = 1` 时向核侧交付 `{w_hi[15:0], w_lo[31:16]}` 且置 `o_ibus_ack = 1`、状态复位回 `0`！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.ServAligner

/-! ### 1. 端口与内部寄存器状态结构体定义 -/

structure AlignerIn where
  rst           : VVal .unsigned 1
  i_ibus_adr    : VVal .unsigned 32
  i_ibus_cyc    : VVal .unsigned 1
  i_wb_ibus_rdt : VVal .unsigned 32
  i_wb_ibus_ack : VVal .unsigned 1

structure AlignerState where
  lower_hw   : VVal .unsigned 16  -- 对照: reg [15:0] lower_hw; (未复位寄存器)
  ctrl_misal : VVal .unsigned 1   -- 对照: reg ctrl_misal;
  deriving DecidableEq, Repr

instance : HasInitX AlignerState where
  initX := { lower_hw := HasInitX.initX, ctrl_misal := HasInitX.initX }

structure AlignerOut where
  o_ibus_rdt    : VVal .unsigned 32
  o_ibus_ack    : VVal .unsigned 1
  o_wb_ibus_adr : VVal .unsigned 32
  o_wb_ibus_cyc : VVal .unsigned 1
  deriving DecidableEq, Repr

/-! ### 2. `serv_aligner` 模块级高可读 RTL 对译 -/

def serv_aligner : VModule AlignerIn AlignerState AlignerOut :=
  VModule.mkSeq fun s inp =>
    -- 对照: assign ibus_rdt_concat = {i_wb_ibus_rdt[15:0], lower_hw};
    let ibus_rdt_concat : VVal .unsigned 32 := inp.i_wb_ibus_rdt⟦15 : 0⟧ ++ s.lower_hw

    -- 对照: assign ack_en = !(i_ibus_adr[1] & !ctrl_misal);
    let ack_en : VVal .unsigned 1 := !ᵥ (inp.i_ibus_adr⟦1⟧ &&& (!ᵥ s.ctrl_misal))

    -- 对照: assign o_wb_ibus_adr = ctrl_misal ? (i_ibus_adr + 32'b100) : i_ibus_adr;
    let o_wb_ibus_adr : VVal .unsigned 32 :=
      s.ctrl_misal ?ᵥ (inp.i_ibus_adr + (4 : VVal .unsigned 32)) : inp.i_ibus_adr

    -- 对照: assign o_wb_ibus_cyc = i_ibus_cyc;
    let o_wb_ibus_cyc : VVal .unsigned 1 := inp.i_ibus_cyc

    -- 对照: assign o_ibus_ack = i_wb_ibus_ack & ack_en;
    let o_ibus_ack : VVal .unsigned 1 := inp.i_wb_ibus_ack &&& ack_en

    -- 对照: assign o_ibus_rdt = ctrl_misal ? ibus_rdt_concat : i_wb_ibus_rdt;
    let o_ibus_rdt : VVal .unsigned 32 :=
      s.ctrl_misal ?ᵥ ibus_rdt_concat : inp.i_wb_ibus_rdt

    -- 对照: always @(posedge clk) if (i_wb_ibus_ack) lower_hw <= i_wb_ibus_rdt[31:16];
    let next_lower_hw : VVal .unsigned 16 :=
      inp.i_wb_ibus_ack ?ᵥ inp.i_wb_ibus_rdt⟦31 : 16⟧ : s.lower_hw

    -- 对照: always @(posedge clk) if (rst) ctrl_misal <= 0; else if (i_wb_ibus_ack & i_ibus_adr[1]) ctrl_misal <= !ctrl_misal;
    let toggle_cond : VVal .unsigned 1 := inp.i_wb_ibus_ack &&& inp.i_ibus_adr⟦1⟧
    let next_ctrl_misal : VVal .unsigned 1 :=
      inp.rst ?ᵥ (0 : VVal .unsigned 1) :
        (toggle_cond ?ᵥ (!ᵥ s.ctrl_misal) : s.ctrl_misal)

    ( { lower_hw := next_lower_hw, ctrl_misal := next_ctrl_misal },
      { o_ibus_rdt := o_ibus_rdt
        o_ibus_ack := o_ibus_ack
        o_wb_ibus_adr := o_wb_ibus_adr
        o_wb_ibus_cyc := o_wb_ibus_cyc } )

/-! ### 3. 形式化功能规格证明（零 `sorry`） -/

/-- 规格定理 1（32 位字对齐取指单拍直通）：
    当状态处于 `ctrl_misal = 0`、无复位 `rst = 0` 且请求 PC 为 32 位字对齐（`adr[1] = 0`）时：
    - 访存地址原样透传 `o_wb_ibus_adr = i_ibus_adr`；
    - 应答与指令字零开销直通 `o_ibus_ack = i_wb_ibus_ack`、`o_ibus_rdt = i_wb_ibus_rdt`；
    - 下一拍状态保持 `ctrl_misal = 0`（即使未复位寄存器 `lower_hw` 仍含上电 `'bx` 亦绝不影响对齐取指！）。 -/
theorem serv_aligner_aligned_spec (s : AlignerState) (inp : AlignerIn)
    (h_idle : s.ctrl_misal = 0)
    (h_nrst : inp.rst = 0)
    (h_ack2 : inp.i_wb_ibus_ack.isTwoState = true)
    (h_alig : inp.i_ibus_adr⟦1⟧ = 0) :
    let (s', out) := serv_aligner.eval s inp
    out.o_wb_ibus_adr = inp.i_ibus_adr ∧
    out.o_ibus_ack = inp.i_wb_ibus_ack ∧
    out.o_ibus_rdt = inp.i_wb_ibus_rdt ∧
    s'.ctrl_misal = 0 := by
  rcases s with ⟨⟨⟨lhv, lhx⟩⟩, cm⟩
  subst h_idle
  revert h_alig h_ack2
  rcases inp with ⟨rst, ⟨⟨adrv, adrx⟩⟩, ⟨⟨cycv, cycx⟩⟩, ⟨⟨rdtv, rdtx⟩⟩, ⟨⟨ackv, ackx⟩⟩⟩
  subst h_nrst
  intro h_alig h_ack2
  dsimp [serv_aligner] at *
  v05_decide

/-- 规格定理 2（16 位半字非对齐跨字拼接完整两阶段事务证明）：
    从 `ctrl_misal = 0` 出发（无论 `lower_hw` 初态是否为全 `'bx`！），对任意非对齐地址 `pc`（`pc[1] = 1`）：
    - 第 1 阶段（`inp1` 收到低地址字 `w_lo` 且 `wb_ack = 1`）：
      向外请求 `pc`，对 CPU 屏蔽应答 `out1.o_ibus_ack = 0`，并进入 `s1.ctrl_misal = 1`；
    - 第 2 阶段（`inp2` 保持同一 `pc`，收到高地址字 `w_hi` 且 `wb_ack = 1`）：
      向外请求 `pc + 4`，向 CPU 发出有效应答 `out2.o_ibus_ack = 1`，
      交付精确重组的 32 位跨边界指令 `out2.o_ibus_rdt = {w_hi[15:0], w_lo[31:16]}`，并将 `s2.ctrl_misal` 归零！ -/
theorem serv_aligner_misaligned_two_phase_spec
    (s0 : AlignerState)
    (pc w_lo w_hi : VVal .unsigned 32)
    (cyc1 cyc2 : VVal .unsigned 1)
    (h_idle : s0.ctrl_misal = 0)
    (h_mis  : pc⟦1⟧ = 1) :
    let inp1 : AlignerIn :=
      { rst := 0, i_ibus_adr := pc, i_ibus_cyc := cyc1, i_wb_ibus_rdt := w_lo, i_wb_ibus_ack := 1 }
    let (s1, out1) := serv_aligner.eval s0 inp1
    let inp2 : AlignerIn :=
      { rst := 0, i_ibus_adr := pc, i_ibus_cyc := cyc2, i_wb_ibus_rdt := w_hi, i_wb_ibus_ack := 1 }
    let (s2, out2) := serv_aligner.eval s1 inp2
    out1.o_wb_ibus_adr = pc ∧
    out1.o_ibus_ack = 0 ∧
    s1.ctrl_misal = 1 ∧
    out2.o_wb_ibus_adr = (pc + (4 : VVal .unsigned 32)) ∧
    out2.o_ibus_ack = 1 ∧
    out2.o_ibus_rdt = (w_hi⟦15 : 0⟧ ++ w_lo⟦31 : 16⟧) ∧
    s2.ctrl_misal = 0 := by
  rcases s0 with ⟨⟨⟨lhv, lhx⟩⟩, cm⟩
  subst h_idle
  revert h_mis
  rcases pc with ⟨⟨pcv, pcx⟩⟩
  rcases w_lo with ⟨⟨wlv, wlx⟩⟩
  rcases w_hi with ⟨⟨whv, whx⟩⟩
  rcases cyc1 with ⟨⟨c1v, c1x⟩⟩
  rcases cyc2 with ⟨⟨c2v, c2x⟩⟩
  intro h_mis
  dsimp [serv_aligner] at *
  v05_decide

end GoldenCases.ServAligner
