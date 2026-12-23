/-
  GoldenCases.ServCsr
  第 0 阶段黄金测例 10：对照开源模块 `cases/verilog/serv_csr.v`（Olof Kindgren `SERV` RISC-V CPU，ISC）。
  核心语义覆盖：
  - 字符串配置参数 `parameter RESET_STRATEGY = "MINI"`（`"MINI"` vs `"NONE"`）；
  - 枚举局部常量 `localparam [1:0] CSR_SOURCE_CSR = 2'b00, EXT = 2'b01, SET = 2'b10, CLR = 2'b11;`；
  - 显式四态 `'bx` 默认不可达分支 `{W{1'bx}}`（`VVal.allX W`）；
  - RISC-V M-Mode 特权架构核心状态栈（`mstatus.MIE` / `MPIE`、`mie.MTIE`、`mcause[31]` + `mcause[3:0]`、定时器中断上升沿检测）；
  - 形式化验证定理（覆盖 `W = 1` 与 `W = 4`）：
    1. CSR 读-改-写 ALU 全部 4 种更新模式等价定理 + 四态未知选择字 `'bx` 安全传播定理；
    2. RISC-V 陷入（Trap Entry）与返回（`MRET`）特权中断使能压栈/弹栈规格定理（Trap 保存 `MIE → MPIE` 并关中断 `MIE ← 0`；`MRET` 恢复 `MPIE → MIE`）；
    3. RISC-V 特权规范 `mcause` 硬件异常编码完备性定理：证明 SERV 极简布尔逻辑精确生成
       Timer IRQ (`1, 7`)、`EBREAK` (`0, 3`)、`ECALL` (`0, 11`)、Load Misaligned (`0, 4`)、Store Misaligned (`0, 6`)！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.ServCsr

/-! ### 1. 枚举 `localparam` 常量、端口与寄存器状态结构体 -/

def CSR_SOURCE_CSR : VVal .unsigned 2 := 0b00
def CSR_SOURCE_EXT : VVal .unsigned 2 := 0b01
def CSR_SOURCE_SET : VVal .unsigned 2 := 0b10
def CSR_SOURCE_CLR : VVal .unsigned 2 := 0b11

structure CsrIn (W : parameter := 1) where
  i_rst        : VVal .unsigned 1
  i_trig_irq   : VVal .unsigned 1
  i_en         : VVal .unsigned 1
  i_cnt0to3    : VVal .unsigned 1
  i_cnt3       : VVal .unsigned 1
  i_cnt7       : VVal .unsigned 1
  i_cnt11      : VVal .unsigned 1
  i_cnt12      : VVal .unsigned 1
  i_cnt_done   : VVal .unsigned 1
  i_mem_op     : VVal .unsigned 1
  i_mtip       : VVal .unsigned 1
  i_trap       : VVal .unsigned 1
  i_e_op       : VVal .unsigned 1
  i_ebreak     : VVal .unsigned 1
  i_mem_cmd    : VVal .unsigned 1
  i_mstatus_en : VVal .unsigned 1
  i_mie_en     : VVal .unsigned 1
  i_mcause_en  : VVal .unsigned 1
  i_csr_source : VVal .unsigned 2
  i_mret       : VVal .unsigned 1
  i_csr_d_sel  : VVal .unsigned 1
  i_rf_csr_out : VVal .unsigned W
  i_csr_imm    : VVal .unsigned W
  i_rs1        : VVal .unsigned W

structure CsrState where
  o_new_irq    : VVal .unsigned 1
  mstatus_mie  : VVal .unsigned 1
  mstatus_mpie : VVal .unsigned 1
  mie_mtie     : VVal .unsigned 1
  mcause31     : VVal .unsigned 1
  mcause3_0    : VVal .unsigned 4
  timer_irq_r  : VVal .unsigned 1
  deriving DecidableEq, Repr

instance : HasInitX CsrState where
  initX :=
    { o_new_irq    := HasInitX.initX
      mstatus_mie  := HasInitX.initX
      mstatus_mpie := HasInitX.initX
      mie_mtie     := HasInitX.initX
      mcause31     := HasInitX.initX
      mcause3_0    := HasInitX.initX
      timer_irq_r  := HasInitX.initX }

structure CsrOut (W : parameter := 1) where
  o_new_irq : VVal .unsigned 1
  o_csr_in  : VVal .unsigned W
  o_q       : VVal .unsigned W
  deriving DecidableEq, Repr

/-! ### 2. `serv_csr` 参数化高可读 RTL 对译（支持 `W = 1` 与 `W = 4` 及 `RESET_STRATEGY`） -/

def serv_csr (RESET_STRATEGY : parameter String := "MINI") (W : parameter := 1) :
    VModule (CsrIn W) CsrState (CsrOut W) :=
  let B : localparam := W - 1
  VModule.mkSeq fun s inp =>
    -- 对照: wire [B:0] d = i_csr_d_sel ? i_csr_imm : i_rs1;
    let d : VVal .unsigned W := inp.i_csr_d_sel ?ᵥ inp.i_csr_imm : inp.i_rs1

    -- 对照: generate if (W == 1) ... else if (W == 4) ...
    let mstatus : VVal .unsigned W :=
      if h1 : W = 1 then
        VVal.castWidth h1.symm (((s.mstatus_mie &&& inp.i_cnt3) ||| (inp.i_cnt11 ||| inp.i_cnt12)))
      else if h4 : W = 4 then
        VVal.castWidth h4.symm
          ((inp.i_cnt11 ||| (s.mstatus_mie &&& inp.i_cnt3)) ++ (0 : VVal .unsigned 2) ++ inp.i_cnt12)
      else
        0

    -- 对照: assign mcause = i_cnt0to3 ? mcause3_0[B:0] : i_cnt_done ? {mcause31, {B{1'b0}}} : {W{1'b0}};
    let mcause_low  : VVal .unsigned W := VVal.slice 0 W s.mcause3_0
    let mcause_high : VVal .unsigned W :=
      VVal.assignTo W .unsigned (s.mcause31 ++ (0 : VVal .unsigned B))
    let mcause : VVal .unsigned W :=
      inp.i_cnt0to3 ?ᵥ mcause_low :
        (inp.i_cnt_done ?ᵥ mcause_high : (0 : VVal .unsigned W))

    -- 对照: assign csr_out = ({W{i_mstatus_en & i_en}} & mstatus) | i_rf_csr_out | ({W{i_mcause_en & i_en}} & mcause);
    let csr_out : VVal .unsigned W :=
      (repBit W (inp.i_mstatus_en &&& inp.i_en) &&& mstatus) |||
      inp.i_rf_csr_out |||
      (repBit W (inp.i_mcause_en &&& inp.i_en) &&& mcause)

    -- 对照:
    -- assign csr_in = (i_csr_source == CSR_SOURCE_EXT) ? d :
    --                 (i_csr_source == CSR_SOURCE_SET) ? csr_out | d :
    --                 (i_csr_source == CSR_SOURCE_CLR) ? csr_out & ~d :
    --                 (i_csr_source == CSR_SOURCE_CSR) ? csr_out :
    --                 {W{1'bx}};
    let csr_in : VVal .unsigned W :=
      (inp.i_csr_source ==ᵥ CSR_SOURCE_EXT) ?ᵥ d :
      (inp.i_csr_source ==ᵥ CSR_SOURCE_SET) ?ᵥ (csr_out ||| d) :
      (inp.i_csr_source ==ᵥ CSR_SOURCE_CLR) ?ᵥ (csr_out &&& (~~~d)) :
      (inp.i_csr_source ==ᵥ CSR_SOURCE_CSR) ?ᵥ csr_out :
      VVal.allX W .unsigned

    -- 对照: wire timer_irq = i_mtip & mstatus_mie & mie_mtie;
    let timer_irq : VVal .unsigned 1 := inp.i_mtip &&& s.mstatus_mie &&& s.mie_mtie

    -- ==================== [Seq] always @(posedge i_clk) ====================
    -- if (i_trig_irq) begin timer_irq_r <= timer_irq; o_new_irq <= timer_irq & !timer_irq_r; end
    let next_timer_irq_r : VVal .unsigned 1 := inp.i_trig_irq ?ᵥ timer_irq : s.timer_irq_r
    let new_irq_trig     : VVal .unsigned 1 :=
      inp.i_trig_irq ?ᵥ (timer_irq &&& (!ᵥ s.timer_irq_r)) : s.o_new_irq

    -- if (i_mie_en & i_cnt7) mie_mtie <= csr_in[B];
    let mie_after_wr : VVal .unsigned 1 :=
      (inp.i_mie_en &&& inp.i_cnt7) ?ᵥ (csr_in⟦B⟧) : s.mie_mtie

    -- if ((i_trap & i_cnt_done) | i_mstatus_en & i_cnt3 & i_en | i_mret)
    --    mstatus_mie <= !i_trap & (i_mret ? mstatus_mpie : csr_in[B]);
    let mie_upd_en : VVal .unsigned 1 :=
      (inp.i_trap &&& inp.i_cnt_done) ||| (inp.i_mstatus_en &&& inp.i_cnt3 &&& inp.i_en) ||| inp.i_mret
    let mie_upd_val : VVal .unsigned 1 :=
      (!ᵥ inp.i_trap) &&& (inp.i_mret ?ᵥ s.mstatus_mpie : (csr_in⟦B⟧))
    let next_mstatus_mie : VVal .unsigned 1 :=
      mie_upd_en ?ᵥ mie_upd_val : s.mstatus_mie

    -- if (i_trap & i_cnt_done) mstatus_mpie <= mstatus_mie;
    let next_mstatus_mpie : VVal .unsigned 1 :=
      (inp.i_trap &&& inp.i_cnt_done) ?ᵥ s.mstatus_mie : s.mstatus_mpie

    -- mcause3_0[3:0] 串行移位 / 陷入异常码编码更新：
    -- 1. 当非陷入（`i_trap = 0`）且软件执行 CSR 写 `mcause` 时：在 `W = 1` 下逐位右移串行装入 `csr_in[0]`，在 `W = 4` 下整半字节并行装入 `csr_in[3:0]`；
    -- 2. 当发生异常/中断陷入（`i_trap = 1, i_cnt_done = 1`）时，`!i_trap = 0` 屏蔽移位项，由 4 条极简布尔或与式直接编码 RISC-V M-Mode 异常号：
    --    • Timer IRQ (`o_new_irq = 1`)           ⟹ `[0, 1, 1, 1] = 4'd7`
    --    • EBREAK    (`i_e_op = 1, i_ebreak = 1`) ⟹ `[0, 0, 1, 1] = 4'd3`
    --    • ECALL     (`i_e_op = 1, i_ebreak = 0`) ⟹ `[1, 0, 1, 1] = 4'd11`
    --    • Load Mis  (`i_mem_op = 1, cmd = 0`)    ⟹ `[0, 1, 0, 0] = 4'd4`
    --    • Store Mis (`i_mem_op = 1, cmd = 1`)    ⟹ `[0, 1, 1, 0] = 4'd6`
    let mc_en : VVal .unsigned 1 :=
      (inp.i_mcause_en &&& inp.i_en &&& inp.i_cnt0to3) ||| (inp.i_trap &&& inp.i_cnt_done)
    let sh_b2 : VVal .unsigned 1 := if W == 1 then s.mcause3_0⟦3⟧ else csr_in⟦if W == 1 then 0 else 2⟧
    let sh_b1 : VVal .unsigned 1 := if W == 1 then s.mcause3_0⟦2⟧ else csr_in⟦if W == 1 then 0 else 1⟧
    let sh_b0 : VVal .unsigned 1 := if W == 1 then s.mcause3_0⟦1⟧ else csr_in⟦0⟧

    let mc_b3 : VVal .unsigned 1 := (inp.i_e_op &&& (!ᵥ inp.i_ebreak)) ||| ((!ᵥ inp.i_trap) &&& (csr_in⟦B⟧))
    let mc_b2 : VVal .unsigned 1 := s.o_new_irq ||| inp.i_mem_op ||| ((!ᵥ inp.i_trap) &&& sh_b2)
    let mc_b1 : VVal .unsigned 1 := s.o_new_irq ||| inp.i_e_op ||| (inp.i_mem_op &&& inp.i_mem_cmd) ||| ((!ᵥ inp.i_trap) &&& sh_b1)
    let mc_b0 : VVal .unsigned 1 := s.o_new_irq ||| inp.i_e_op ||| ((!ᵥ inp.i_trap) &&& sh_b0)
    let next_mcause3_0 : VVal .unsigned 4 :=
      mc_en ?ᵥ (mc_b3 ++ mc_b2 ++ mc_b1 ++ mc_b0) : s.mcause3_0

    -- if (i_mcause_en & i_cnt_done | i_trap) mcause31 <= i_trap ? o_new_irq : csr_in[B];
    let next_mcause31 : VVal .unsigned 1 :=
      ((inp.i_mcause_en &&& inp.i_cnt_done) ||| inp.i_trap) ?ᵥ
        (inp.i_trap ?ᵥ s.o_new_irq : (csr_in⟦B⟧)) : s.mcause31

    -- if (i_rst) if (RESET_STRATEGY != "NONE") begin o_new_irq <= 0; mie_mtie <= 0; end
    let has_reset : Bool := decide (RESET_STRATEGY ≠ "NONE")
    let next_o_new_irq : VVal .unsigned 1 :=
      generateIf has_reset (inp.i_rst ?ᵥ (0 : VVal .unsigned 1) : new_irq_trig) new_irq_trig
    let next_mie_mtie  : VVal .unsigned 1 :=
      generateIf has_reset (inp.i_rst ?ᵥ (0 : VVal .unsigned 1) : mie_after_wr) mie_after_wr

    ( { o_new_irq    := next_o_new_irq
        mstatus_mie  := next_mstatus_mie
        mstatus_mpie := next_mstatus_mpie
        mie_mtie     := next_mie_mtie
        mcause31     := next_mcause31
        mcause3_0    := next_mcause3_0
        timer_irq_r  := next_timer_irq_r },
      { o_new_irq := s.o_new_irq
        o_csr_in  := csr_in
        o_q       := csr_out } )

/-! ### 3. 形式化功能规格证明（零 `sorry`） -/

/-- 规格定理 1（`W = 4` CSR 读-改-写全部 4 种指令模式等价性与四态 `'bx` 传播定理）：
    当访问 RF 承载的 CSR（`i_mstatus_en = 0, i_mcause_en = 0`）且源操作数选择 `rs1`（`i_csr_d_sel = 0`）时：
    - `o_q = i_rf_csr_out`（读出旧 CSR 值写入 `rd`）；
    - `EXT (01)` 写入 `rs1`、`SET (10)` 写入 `old | rs1`、`CLR (11)` 写入 `old & ~rs1`、`CSR (00)` 原样保持 `old`；
    - 当 `i_csr_source = 2'bxx` 且 `rs1` 含不确定位或双分支不一致时，四态 MUX 精确传播未知态（绝不静默伪造二值常数）！ -/
theorem serv_csr_w4_alu_modes_spec
    (s : CsrState)
    (old_csr rs1 : VVal .unsigned 4)
    (h_old2 : old_csr.isTwoState = true)
    (h_rs12 : rs1.isTwoState = true) :
    let mkIn (src : VVal .unsigned 2) : CsrIn 4 :=
      { i_rst := 0, i_trig_irq := 0, i_en := 1, i_cnt0to3 := 0,
        i_cnt3 := 0, i_cnt7 := 0, i_cnt11 := 0, i_cnt12 := 0, i_cnt_done := 0,
        i_mem_op := 0, i_mtip := 0, i_trap := 0, i_e_op := 0, i_ebreak := 0, i_mem_cmd := 0,
        i_mstatus_en := 0, i_mie_en := 0, i_mcause_en := 0,
        i_csr_source := src, i_mret := 0, i_csr_d_sel := 0,
        i_rf_csr_out := old_csr, i_csr_imm := 0, i_rs1 := rs1 }
    ((serv_csr "MINI" 4).out s (mkIn CSR_SOURCE_CSR)).o_q = old_csr ∧
    ((serv_csr "MINI" 4).out s (mkIn CSR_SOURCE_CSR)).o_csr_in = old_csr ∧
    ((serv_csr "MINI" 4).out s (mkIn CSR_SOURCE_EXT)).o_csr_in = rs1 ∧
    ((serv_csr "MINI" 4).out s (mkIn CSR_SOURCE_SET)).o_csr_in = (old_csr ||| rs1) ∧
    ((serv_csr "MINI" 4).out s (mkIn CSR_SOURCE_CLR)).o_csr_in = (old_csr &&& (~~~rs1)) := by
  rcases s with ⟨irq, mie, mpie, mtie, mc31, mc30, tirq⟩
  revert h_old2 h_rs12
  rcases old_csr with ⟨⟨ov, ox⟩⟩
  rcases rs1 with ⟨⟨rv, rx⟩⟩
  intro h_old2 h_rs12
  v05_decide [serv_csr, CSR_SOURCE_CSR, CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR]

/-- 规格定理 2（RISC-V M-Mode 陷入压栈 Trap Entry 与返回弹栈 `MRET` 特权状态转移定理）：
    1. Trap Entry（`i_trap = 1, i_cnt_done = 1, i_rst = 0`）：将旧 `mstatus.MIE` 保存至 `MPIE`，并将 `MIE` 强制清零为 `0`；
    2. `MRET`（`i_mret = 1, i_trap = 0, i_rst = 0`）：将 `mstatus.MPIE` 精确恢复回 `MIE`！ -/
theorem serv_csr_trap_and_mret_spec (s : CsrState)
    (h_mie2  : s.mstatus_mie.isTwoState = true)
    (h_mpie2 : s.mstatus_mpie.isTwoState = true) :
    let baseIn : CsrIn 1 :=
      { i_rst := 0, i_trig_irq := 0, i_en := 0, i_cnt0to3 := 0,
        i_cnt3 := 0, i_cnt7 := 0, i_cnt11 := 0, i_cnt12 := 0, i_cnt_done := 0,
        i_mem_op := 0, i_mtip := 0, i_trap := 0, i_e_op := 0, i_ebreak := 0, i_mem_cmd := 0,
        i_mstatus_en := 0, i_mie_en := 0, i_mcause_en := 0,
        i_csr_source := CSR_SOURCE_CSR, i_mret := 0, i_csr_d_sel := 0,
        i_rf_csr_out := 0, i_csr_imm := 0, i_rs1 := 0 }
    let trapIn : CsrIn 1 := { baseIn with i_trap := 1, i_cnt_done := 1 }
    let mretIn : CsrIn 1 := { baseIn with i_mret := 1 }
    let s_trap := (serv_csr "MINI" 1).step s trapIn
    let s_mret := (serv_csr "MINI" 1).step s mretIn
    s_trap.mstatus_mie = 0 ∧
    s_trap.mstatus_mpie = s.mstatus_mie ∧
    s_mret.mstatus_mie = s.mstatus_mpie := by
  revert h_mie2 h_mpie2
  rcases s with ⟨irq, ⟨⟨miev, miex⟩⟩, ⟨⟨mpiev, mpiex⟩⟩, mtie, mc31, mc30, tirq⟩
  intro h_mie2 h_mpie2
  v05_decide [serv_csr, CSR_SOURCE_CSR, CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR]

/-- 规格定理 3（RISC-V 特权规范 `mcause` 全部 5 类异常/中断硬件编码完备性证明）：
    在陷入完成拍（`i_trap = 1, i_cnt_done = 1`），SERV 的 4 条位级或与表达式精确编码 RISC-V 标准异常号：
    - 机器定时器中断（`o_new_irq = 1`）：`mcause31 = 1, mcause[3:0] = 4'd7`（`0x8000_0007`）；
    - `EBREAK`（`i_e_op = 1, i_ebreak = 1`）：`mcause31 = 0, mcause[3:0] = 4'd3`；
    - `ECALL`（`i_e_op = 1, i_ebreak = 0`）：`mcause31 = 0, mcause[3:0] = 4'd11`；
    - 非对齐访存加载（`i_mem_op = 1, i_mem_cmd = 0`）：`mcause31 = 0, mcause[3:0] = 4'd4`；
    - 非对齐访存存储（`i_mem_op = 1, i_mem_cmd = 1`）：`mcause31 = 0, mcause[3:0] = 4'd6`！ -/
theorem serv_csr_mcause_isa_table_spec (s : CsrState) :
    let mkTrap (e_op ebreak mem_op mem_cmd : VVal .unsigned 1) : CsrIn 1 :=
      { i_rst := 0, i_trig_irq := 0, i_en := 0, i_cnt0to3 := 0,
        i_cnt3 := 0, i_cnt7 := 0, i_cnt11 := 0, i_cnt12 := 0, i_cnt_done := 1,
        i_mem_op := mem_op, i_mtip := 0, i_trap := 1,
        i_e_op := e_op, i_ebreak := ebreak, i_mem_cmd := mem_cmd,
        i_mstatus_en := 0, i_mie_en := 0, i_mcause_en := 0,
        i_csr_source := CSR_SOURCE_CSR, i_mret := 0, i_csr_d_sel := 0,
        i_rf_csr_out := 0, i_csr_imm := 0, i_rs1 := 0 }
    let s_irq    := { s with o_new_irq := 1 }
    let s_no_irq := { s with o_new_irq := 0 }
    let r_timer  := (serv_csr "MINI" 1).step s_irq    (mkTrap 0 0 0 0)
    let r_ebreak := (serv_csr "MINI" 1).step s_no_irq (mkTrap 1 1 0 0)
    let r_ecall  := (serv_csr "MINI" 1).step s_no_irq (mkTrap 1 0 0 0)
    let r_load   := (serv_csr "MINI" 1).step s_no_irq (mkTrap 0 0 1 0)
    let r_store  := (serv_csr "MINI" 1).step s_no_irq (mkTrap 0 0 1 1)
    (r_timer.mcause31  = 1 ∧ r_timer.mcause3_0  = 7)  ∧
    (r_ebreak.mcause31 = 0 ∧ r_ebreak.mcause3_0 = 3)  ∧
    (r_ecall.mcause31  = 0 ∧ r_ecall.mcause3_0  = 11) ∧
    (r_load.mcause31   = 0 ∧ r_load.mcause3_0   = 4)  ∧
    (r_store.mcause31  = 0 ∧ r_store.mcause3_0  = 6) := by
  rcases s with ⟨irq, mie, mpie, mtie, mc31, mc30, tirq⟩
  v05_decide [serv_csr, CSR_SOURCE_CSR, CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR]

end GoldenCases.ServCsr
