/-
  ModuleCases.ServCsr
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 10：
  对照 `cases/verilog/serv_csr.v`（并验证与 `GoldenCases.ServCsr` 的无限周期全轨迹等价性）。

  自顶向下调用链核验：
  - 顶层：`def serv_csr (RESET_STRATEGY : parameter String := "MINI") (W : parameter := 1) : Module (CsrIn W) (CsrOut W)`；
  - 端口层：精准还原 Verilog 声明中的 `output reg o_new_irq`（类型为 `reg 1`！）与 `output wire [B:0] o_csr_in, o_q`（类型为 `wire W`！）；
  - 内部逻辑层：`always_posedge` 驱动 7 路架构 CSR 寄存器，`assign` 驱动 `d`、`mstatus`、`mcause`、`csr_out`、`csr_in`、`timer_irq` 等全部内部 `wire` 信号。
-/
import Verilog05.Prelude
import GoldenCases.ServCsr

open Verilog05

namespace ModuleCases.ServCsr

open GoldenCases.ServCsr (CsrState CSR_SOURCE_CSR CSR_SOURCE_EXT CSR_SOURCE_SET CSR_SOURCE_CLR)

/-! ### 1. 原名信号级端口定义（保留 `output reg` 与 `output wire` 区分） -/

structure CsrIn (W : parameter := 1) where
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
  i_rf_csr_out : wire W
  i_csr_imm    : wire W
  i_rs1        : wire W

structure CsrOut (W : parameter := 1) where
  o_new_irq : reg 1   -- 对照: output reg o_new_irq
  o_csr_in  : wire W  -- 对照: output wire [B:0] o_csr_in
  o_q       : wire W  -- 对照: output wire [B:0] o_q

/-! ### 2. 以 `Module` + `always_posedge` + `assign` 构建的 `serv_csr` -/

@[simp] def csrEvalComb (W : parameter) (inp : CsrIn W) (t : Nat) (s : CsrState) :
    VVal .unsigned W × VVal .unsigned W × VVal .unsigned 1 :=
  let B : localparam := W - 1
  -- 1. 选择 CSR 写操作数来源（立即数 `i_csr_imm` 或寄存器 `i_rs1`）
  let d : VVal .unsigned W := (inp.i_csr_d_sel t) ?ᵥ (inp.i_csr_imm t) : (inp.i_rs1 t)
  -- 2. 按位宽参数 `W = 1 / W = 4` 生成串行读出的 `mstatus` 与 `mcause` 切片
  let mstatus : VVal .unsigned W :=
    if h1 : W = 1 then
      VVal.castWidth h1.symm (((s.mstatus_mie &&& (inp.i_cnt3 t)) ||| ((inp.i_cnt11 t) ||| (inp.i_cnt12 t))))
    else if h4 : W = 4 then
      VVal.castWidth h4.symm
        (((inp.i_cnt11 t) ||| (s.mstatus_mie &&& (inp.i_cnt3 t))) ++ (0 : VVal .unsigned 2) ++ (inp.i_cnt12 t))
    else
      0
  let mcause_low  : VVal .unsigned W := VVal.slice 0 W s.mcause3_0
  let mcause_high : VVal .unsigned W := VVal.assignTo W .unsigned (s.mcause31 ++ (0 : VVal .unsigned B))
  let mcause : VVal .unsigned W :=
    (inp.i_cnt0to3 t) ?ᵥ mcause_low : ((inp.i_cnt_done t) ?ᵥ mcause_high : (0 : VVal .unsigned W))
  -- 3. 聚合当前 CSR 读出总线 `csr_out` 并执行四模式原子读-改-写 ALU（未命中分支产 `'bx`）
  let csr_out : VVal .unsigned W :=
    (repBit W ((inp.i_mstatus_en t) &&& (inp.i_en t)) &&& mstatus) |||
    (inp.i_rf_csr_out t) |||
    (repBit W ((inp.i_mcause_en t) &&& (inp.i_en t)) &&& mcause)
  let csr_in : VVal .unsigned W :=
    ((inp.i_csr_source t) ==ᵥ CSR_SOURCE_EXT) ?ᵥ d :
    ((inp.i_csr_source t) ==ᵥ CSR_SOURCE_SET) ?ᵥ (csr_out ||| d) :
    ((inp.i_csr_source t) ==ᵥ CSR_SOURCE_CLR) ?ᵥ (csr_out &&& (~~~d)) :
    ((inp.i_csr_source t) ==ᵥ CSR_SOURCE_CSR) ?ᵥ csr_out :
    VVal.allX W .unsigned
  -- 4. 定时器中断有效门控 `i_mtip & mstatus_mie & mie_mtie`
  let timer_irq : VVal .unsigned 1 := (inp.i_mtip t) &&& s.mstatus_mie &&& s.mie_mtie
  (csr_out, csr_in, timer_irq)

@[simp] def csrSeqNext (RESET_STRATEGY : parameter String) (W : parameter) (inp : CsrIn W)
    (t : Nat) (s : CsrState) : CsrState :=
  let B : localparam := W - 1
  let (_, csr_in_t, timer_irq_t) := csrEvalComb W inp t s
  -- 1. 定时器中断边沿检测寄存器 `timer_irq_r` 与 `o_new_irq`
  let next_timer_irq_r : VVal .unsigned 1 := (inp.i_trig_irq t) ?ᵥ timer_irq_t : s.timer_irq_r
  let new_irq_trig     : VVal .unsigned 1 :=
    (inp.i_trig_irq t) ?ᵥ (timer_irq_t &&& (!ᵥ s.timer_irq_r)) : s.o_new_irq
  -- 2. `mie.MTIE`、`mstatus.MIE` 与 `mstatus.MPIE` 特权中断使能栈更新（Trap 压栈清零 / MRET 弹栈恢复）
  let mie_after_wr : VVal .unsigned 1 :=
    ((inp.i_mie_en t) &&& (inp.i_cnt7 t)) ?ᵥ (csr_in_t⟦B⟧) : s.mie_mtie
  let mie_upd_en : VVal .unsigned 1 :=
    ((inp.i_trap t) &&& (inp.i_cnt_done t)) |||
    ((inp.i_mstatus_en t) &&& (inp.i_cnt3 t) &&& (inp.i_en t)) |||
    (inp.i_mret t)
  let mie_upd_val : VVal .unsigned 1 :=
    (!ᵥ (inp.i_trap t)) &&& ((inp.i_mret t) ?ᵥ s.mstatus_mpie : (csr_in_t⟦B⟧))
  let next_mstatus_mie : VVal .unsigned 1 := mie_upd_en ?ᵥ mie_upd_val : s.mstatus_mie
  let next_mstatus_mpie : VVal .unsigned 1 :=
    ((inp.i_trap t) &&& (inp.i_cnt_done t)) ?ᵥ s.mstatus_mie : s.mstatus_mpie
  -- 3. `mcause[3:0]` 与 `mcause[31]` 异常码编码或串行移位写入
  let mc_en : VVal .unsigned 1 :=
    ((inp.i_mcause_en t) &&& (inp.i_en t) &&& (inp.i_cnt0to3 t)) |||
    ((inp.i_trap t) &&& (inp.i_cnt_done t))
  let sh_b2 : VVal .unsigned 1 := if W == 1 then s.mcause3_0⟦3⟧ else csr_in_t⟦if W == 1 then 0 else 2⟧
  let sh_b1 : VVal .unsigned 1 := if W == 1 then s.mcause3_0⟦2⟧ else csr_in_t⟦if W == 1 then 0 else 1⟧
  let sh_b0 : VVal .unsigned 1 := if W == 1 then s.mcause3_0⟦1⟧ else csr_in_t⟦0⟧
  let mc_b3 : VVal .unsigned 1 := ((inp.i_e_op t) &&& (!ᵥ (inp.i_ebreak t))) ||| ((!ᵥ (inp.i_trap t)) &&& (csr_in_t⟦B⟧))
  let mc_b2 : VVal .unsigned 1 := s.o_new_irq ||| (inp.i_mem_op t) ||| ((!ᵥ (inp.i_trap t)) &&& sh_b2)
  let mc_b1 : VVal .unsigned 1 := s.o_new_irq ||| (inp.i_e_op t) ||| ((inp.i_mem_op t) &&& (inp.i_mem_cmd t)) ||| ((!ᵥ (inp.i_trap t)) &&& sh_b1)
  let mc_b0 : VVal .unsigned 1 := s.o_new_irq ||| (inp.i_e_op t) ||| ((!ᵥ (inp.i_trap t)) &&& sh_b0)
  let next_mcause3_0 : VVal .unsigned 4 :=
    mc_en ?ᵥ (mc_b3 ++ mc_b2 ++ mc_b1 ++ mc_b0) : s.mcause3_0
  let next_mcause31 : VVal .unsigned 1 :=
    (((inp.i_mcause_en t) &&& (inp.i_cnt_done t)) ||| (inp.i_trap t)) ?ᵥ
      ((inp.i_trap t) ?ᵥ s.o_new_irq : (csr_in_t⟦B⟧)) : s.mcause31
  -- 4. `if (RESET_STRATEGY != "NONE")` 条件复位生成门控（仅复位 `o_new_irq` 与 `mie_mtie`）
  let has_reset : Bool := decide (RESET_STRATEGY ≠ "NONE")
  let next_o_new_irq : VVal .unsigned 1 :=
    generateIf has_reset ((inp.i_rst t) ?ᵥ (0 : VVal .unsigned 1) : new_irq_trig) new_irq_trig
  let next_mie_mtie  : VVal .unsigned 1 :=
    generateIf has_reset ((inp.i_rst t) ?ᵥ (0 : VVal .unsigned 1) : mie_after_wr) mie_after_wr
  { o_new_irq    := next_o_new_irq
    mstatus_mie  := next_mstatus_mie
    mstatus_mpie := next_mstatus_mpie
    mie_mtie     := next_mie_mtie
    mcause31     := next_mcause31
    mcause3_0    := next_mcause3_0
    timer_irq_r  := next_timer_irq_r }

def serv_csr (RESET_STRATEGY : parameter String := "MINI") (W : parameter := 1) :
    Module (CsrIn W) (CsrOut W) :=
  Module.mk fun inp =>
    -- [Seq] 对照 `always @(posedge i_clk)`（上电默认 `'bx` 初态 `HasInitX.initX`）
    let seq_regs : Signal CsrState :=
      always_posedge (csrSeqNext RESET_STRATEGY W inp)

    -- `output reg o_new_irq` 直接为 `reg 1` 信号；`o_csr_in` 与 `o_q` 由 `assign` 驱动为 `wire W` 信号
    let o_new_irq : reg 1  := fun t => (seq_regs t).o_new_irq
    let csr_out   : wire W := assign (fun t => (csrEvalComb W inp t (seq_regs t)).1)
    let csr_in    : wire W := assign (fun t => (csrEvalComb W inp t (seq_regs t)).2.1)
    let o_q       : wire W := assign csr_out
    let o_csr_in  : wire W := assign csr_in
    { o_new_irq, o_csr_in, o_q }

/-! ### 3. 基于 `Module` 端口信号流的形式化规格证明与 Golden 全轨迹等价证明（零 `sorry`） -/

/-- 定理 1（任意周期 `t` CSR 读-改-写 ALU 四模式信号级完备性，`W = 4`）： -/
theorem serv_csr_mod_w4_alu_spec (inp : CsrIn 4) (t : Nat)
    (h_mst  : inp.i_mstatus_en t = 0)
    (h_mca  : inp.i_mcause_en t = 0)
    (h_dsel : inp.i_csr_d_sel t = 0)
    (h_rf2  : (inp.i_rf_csr_out t).isTwoState = true)
    (h_rs2  : (inp.i_rs1 t).isTwoState = true) :
    let u := Module.instantiate "u_csr" (serv_csr "MINI" 4) inp
    u.o_q t = inp.i_rf_csr_out t ∧
    (inp.i_csr_source t = CSR_SOURCE_CSR → u.o_csr_in t = inp.i_rf_csr_out t) ∧
    (inp.i_csr_source t = CSR_SOURCE_EXT → u.o_csr_in t = inp.i_rs1 t) ∧
    (inp.i_csr_source t = CSR_SOURCE_SET → u.o_csr_in t = ((inp.i_rf_csr_out t) ||| (inp.i_rs1 t))) ∧
    (inp.i_csr_source t = CSR_SOURCE_CLR → u.o_csr_in t = ((inp.i_rf_csr_out t) &&& (~~~(inp.i_rs1 t)))) := by
  dsimp only [Module.instantiate, serv_csr, assign, csrEvalComb]
  simp only [↓reduceDIte, Nat.reduceEqDiff]
  rw [h_mst, h_mca, h_dsel]
  generalize (always_posedge _ HasInitX.initX t : CsrState) = st_t
  revert h_rf2 h_rs2
  generalize inp.i_rf_csr_out t = old_csr
  generalize inp.i_rs1 t        = rs1_v
  generalize inp.i_csr_source t = src_v
  generalize inp.i_en t         = en_v
  rcases st_t    with ⟨irq, mie, mpie, mtie, mc31, mc30, tirq⟩
  rcases old_csr with ⟨⟨ov, ox⟩⟩
  rcases rs1_v   with ⟨⟨rv, rx⟩⟩
  intro h_rf2 h_rs2
  refine ⟨by v05_decide, ?_, ?_, ?_, ?_⟩ <;>
    (intro hsrc; subst hsrc; v05_decide [CSR_SOURCE_CSR, CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR])

/-- 定理 2（纯信号级黑盒跨 4 拍特权中断栈回归协议定理，`W = 1`）：
    仅通过外部输入输出 `wire` 引脚观测（无需访问任何私有内部寄存器！）：
    - 第 `t` 拍：通过 CSR 写指令将二值位 `mie_bit` 写入 `mstatus.MIE`；
    - 第 `t + 1` 拍：触发异常陷入（`i_trap = 1, i_cnt_done = 1`）；
    - 第 `t + 2` 拍：通过 `o_q` 读出 `mstatus.MIE`（应已被硬件强制清零为 `0`！），同时执行 `MRET`（`i_mret = 1`）；
    - 第 `t + 3` 拍：再次通过 `o_q` 读出 `mstatus.MIE`，精确恢复为最初写入的 `mie_bit`！ -/
theorem serv_csr_mod_blackbox_trap_mret_roundtrip_spec (inp : CsrIn 1) (t : Nat)
    (mie_bit : VVal .unsigned 1)
    (h_mb2 : mie_bit.isTwoState = true)
    -- Cycle t: Write `mie_bit` into `mstatus.MIE` via CSR_SOURCE_EXT
    (h0_trap : inp.i_trap t = 0) (h0_mret : inp.i_mret t = 0)
    (h0_mst : inp.i_mstatus_en t = 1) (h0_c3 : inp.i_cnt3 t = 1) (h0_en : inp.i_en t = 1)
    (h0_src : inp.i_csr_source t = CSR_SOURCE_EXT) (h0_dsel : inp.i_csr_d_sel t = 1) (h0_imm : inp.i_csr_imm t = mie_bit)
    -- Cycle t + 1: Trap entry (`i_trap = 1, i_cnt_done = 1`)
    (h1_trap : inp.i_trap (t + 1) = 1) (h1_done : inp.i_cnt_done (t + 1) = 1)
    -- Cycle t + 2: Read `mstatus.MIE` (`i_cnt3 = 1, i_mstatus_en = 1, i_en = 1`) while issuing `MRET` (`i_mret = 1`)
    (h2_trap : inp.i_trap (t + 2) = 0) (h2_mret : inp.i_mret (t + 2) = 1)
    (h2_mst : inp.i_mstatus_en (t + 2) = 1) (h2_mca : inp.i_mcause_en (t + 2) = 0)
    (h2_en : inp.i_en (t + 2) = 1) (h2_c3 : inp.i_cnt3 (t + 2) = 1)
    (h2_c11 : inp.i_cnt11 (t + 2) = 0) (h2_c12 : inp.i_cnt12 (t + 2) = 0) (h2_rf : inp.i_rf_csr_out (t + 2) = 0)
    -- Cycle t + 3: Read back restored `mstatus.MIE` on `o_q (t + 3)`!
    (h3_mst : inp.i_mstatus_en (t + 3) = 1) (h3_mca : inp.i_mcause_en (t + 3) = 0)
    (h3_en : inp.i_en (t + 3) = 1) (h3_c3 : inp.i_cnt3 (t + 3) = 1)
    (h3_c11 : inp.i_cnt11 (t + 3) = 0) (h3_c12 : inp.i_cnt12 (t + 3) = 0) (h3_rf : inp.i_rf_csr_out (t + 3) = 0) :
    let u := Module.instantiate "u_csr" (serv_csr "MINI" 1) inp
    u.o_q (t + 2) = 0 ∧
    u.o_q (t + 3) = mie_bit := by
  -- 按 RISC-V 特权级中断栈状态转移分 3 拍逐拍收敛，避免 3 层 `csrSeqNext` 同时展开导致心跳超时：
  let regs := always_posedge (csrSeqNext "MINI" 1 inp) HasInitX.initX
  -- 第 1 步（`t → t + 1`）：CSR_SOURCE_EXT 写指令将二值位 `mie_bit` 写入 `mstatus.MIE`
  have h1_mie : (regs (t + 1)).mstatus_mie = mie_bit := by
    change (csrSeqNext "MINI" 1 inp t (regs t)).mstatus_mie = mie_bit
    dsimp only [csrSeqNext, csrEvalComb]
    simp only [↓reduceDIte]
    rw [h0_trap, h0_mret, h0_mst, h0_c3, h0_en, h0_src, h0_dsel, h0_imm]
    generalize regs t = s0
    revert h_mb2
    rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
    rcases s0 with ⟨_, ⟨⟨miev, miex⟩⟩, ⟨⟨mpiev, mpiex⟩⟩, _, _, _, _⟩
    intro h_mb2
    v05_decide [CSR_SOURCE_EXT]
  -- 第 2 步（`t + 1 → t + 2`）：Trap 陷入同时完成 `MPIE <= MIE`（保存 `mie_bit`）与 `MIE <= 0`（关中断）
  have h2_mie : (regs (t + 2)).mstatus_mie = 0 := by
    change (csrSeqNext "MINI" 1 inp (t + 1) (regs (t + 1))).mstatus_mie = 0
    dsimp only [csrSeqNext, csrEvalComb]
    simp only [↓reduceDIte]
    rw [h1_trap, h1_done, h1_mie]
    generalize regs (t + 1) = s1
    generalize inp.i_mstatus_en (t + 1) = mst1
    generalize inp.i_cnt3 (t + 1)       = c3_1
    generalize inp.i_en (t + 1)         = en1
    generalize inp.i_mret (t + 1)       = mr1
    generalize inp.i_csr_d_sel (t + 1)  = ds1
    generalize inp.i_csr_imm (t + 1)    = im1
    generalize inp.i_rs1 (t + 1)        = rs1
    generalize inp.i_cnt11 (t + 1)      = c11_1
    generalize inp.i_cnt12 (t + 1)      = c12_1
    generalize inp.i_rf_csr_out (t + 1) = rf1
    generalize inp.i_mcause_en (t + 1)  = mca1
    generalize inp.i_cnt0to3 (t + 1)    = c03_1
    generalize inp.i_csr_source (t + 1) = src1
    rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
    rcases s1 with ⟨_, _, ⟨⟨mpiev, mpiex⟩⟩, _, ⟨⟨mc31v, mc31x⟩⟩, ⟨⟨mc30v, mc30x⟩⟩, _⟩
    rcases mst1 with ⟨⟨v1, x1⟩⟩; rcases c3_1 with ⟨⟨v2, x2⟩⟩; rcases en1 with ⟨⟨v3, x3⟩⟩
    rcases mr1 with ⟨⟨v4, x4⟩⟩;  rcases ds1 with ⟨⟨v5, x5⟩⟩;  rcases im1 with ⟨⟨v6, x6⟩⟩
    rcases rs1 with ⟨⟨v7, x7⟩⟩;  rcases c11_1 with ⟨⟨v8, x8⟩⟩; rcases c12_1 with ⟨⟨v9, x9⟩⟩
    rcases rf1 with ⟨⟨v10, x10⟩⟩; rcases mca1 with ⟨⟨v11, x11⟩⟩; rcases c03_1 with ⟨⟨v12, x12⟩⟩
    rcases src1 with ⟨⟨v13, x13⟩⟩
    v05_decide [CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR, CSR_SOURCE_CSR]
  have h2_mpie : (regs (t + 2)).mstatus_mpie = mie_bit := by
    change (csrSeqNext "MINI" 1 inp (t + 1) (regs (t + 1))).mstatus_mpie = mie_bit
    dsimp only [csrSeqNext]
    rw [h1_trap, h1_done, h1_mie]
    generalize (regs (t + 1)).mstatus_mpie = mp1
    rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
    rcases mp1 with ⟨⟨mpv, mpx⟩⟩
    v05_decide
  -- 第 3 步（`t + 2 → t + 3`）：执行 `MRET`（`i_trap = 0, i_mret = 1`），将 `MPIE` 弹栈恢复回 `MIE`
  have h3_mie : (regs (t + 3)).mstatus_mie = mie_bit := by
    change (csrSeqNext "MINI" 1 inp (t + 2) (regs (t + 2))).mstatus_mie = mie_bit
    dsimp only [csrSeqNext, csrEvalComb]
    simp only [↓reduceDIte]
    rw [h2_trap, h2_mret, h2_mst, h2_mca, h2_en, h2_c3, h2_c11, h2_c12, h2_rf, h2_mie, h2_mpie]
    generalize inp.i_csr_d_sel (t + 2)  = ds2
    generalize inp.i_csr_imm (t + 2)    = im2
    generalize inp.i_rs1 (t + 2)        = rs2
    generalize inp.i_cnt_done (t + 2)   = cd2
    generalize inp.i_cnt0to3 (t + 2)    = c03_2
    generalize inp.i_csr_source (t + 2) = src2
    generalize regs (t + 2) = s2
    revert h_mb2
    rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
    rcases s2 with ⟨_, _, _, _, ⟨⟨mc31v, mc31x⟩⟩, ⟨⟨mc30v, mc30x⟩⟩, _⟩
    rcases ds2 with ⟨⟨v1, x1⟩⟩; rcases im2 with ⟨⟨v2, x2⟩⟩; rcases rs2 with ⟨⟨v3, x3⟩⟩
    rcases cd2 with ⟨⟨v4, x4⟩⟩; rcases c03_2 with ⟨⟨v5, x5⟩⟩; rcases src2 with ⟨⟨v6, x6⟩⟩
    intro h_mb2
    v05_decide [CSR_SOURCE_EXT, CSR_SOURCE_SET, CSR_SOURCE_CLR, CSR_SOURCE_CSR]
  -- 第 4 步：通过外部输出线网 `u.o_q` 在第 `t + 2` 拍与第 `t + 3` 拍观测 `mstatus.MIE` 的黑盒读出值
  dsimp only [Module.instantiate, serv_csr, assign, csrEvalComb]
  simp only [↓reduceDIte, VVal.assignTo_self]
  change (let s2 := regs (t + 2); let s3 := regs (t + 3)
          ((repBit 1 ((inp.i_mstatus_en (t + 2)) &&& (inp.i_en (t + 2))) &&&
            VVal.castWidth _ ((s2.mstatus_mie &&& (inp.i_cnt3 (t + 2))) ||| ((inp.i_cnt11 (t + 2)) ||| (inp.i_cnt12 (t + 2))))) |||
           (inp.i_rf_csr_out (t + 2)) |||
           (repBit 1 ((inp.i_mcause_en (t + 2)) &&& (inp.i_en (t + 2))) &&& _)) = 0 ∧
          ((repBit 1 ((inp.i_mstatus_en (t + 3)) &&& (inp.i_en (t + 3))) &&&
            VVal.castWidth _ ((s3.mstatus_mie &&& (inp.i_cnt3 (t + 3))) ||| ((inp.i_cnt11 (t + 3)) ||| (inp.i_cnt12 (t + 3))))) |||
           (inp.i_rf_csr_out (t + 3)) |||
           (repBit 1 ((inp.i_mcause_en (t + 3)) &&& (inp.i_en (t + 3))) &&& _)) = mie_bit)
  dsimp only
  rw [h2_mst, h2_mca, h2_en, h2_c3, h2_c11, h2_c12, h2_rf, h2_mie,
      h3_mst, h3_mca, h3_en, h3_c3, h3_c11, h3_c12, h3_rf, h3_mie]
  generalize inp.i_cnt0to3 (t + 2)  = c03_2
  generalize inp.i_cnt_done (t + 2) = cd2
  generalize inp.i_cnt0to3 (t + 3)  = c03_3
  generalize inp.i_cnt_done (t + 3) = cd3
  generalize regs (t + 2) = s2
  generalize regs (t + 3) = s3
  revert h_mb2
  rcases mie_bit with ⟨⟨mbv, mbx⟩⟩
  rcases s2 with ⟨_, _, _, _, ⟨⟨mc31v2, mc31x2⟩⟩, ⟨⟨mc30v2, mc30x2⟩⟩, _⟩
  rcases s3 with ⟨_, _, _, _, ⟨⟨mc31v3, mc31x3⟩⟩, ⟨⟨mc30v3, mc30x3⟩⟩, _⟩
  rcases c03_2 with ⟨⟨v1, x1⟩⟩; rcases cd2 with ⟨⟨v2, x2⟩⟩
  rcases c03_3 with ⟨⟨v3, x3⟩⟩; rcases cd3 with ⟨⟨v4, x4⟩⟩
  intro h_mb2
  v05_decide

/-- 定理 3（与 `GoldenCases.ServCsr` 在任意参数与无限时钟周期 `∀ t : Nat` 上的全轨迹严格等价）： -/
theorem serv_csr_equiv_golden (RESET_STRATEGY : parameter String) (W : parameter)
    (s_in : Signal (GoldenCases.ServCsr.CsrIn W)) :
    let inp : CsrIn W :=
      { i_rst        := fun t => (s_in t).i_rst
        i_trig_irq   := fun t => (s_in t).i_trig_irq
        i_en         := fun t => (s_in t).i_en
        i_cnt0to3    := fun t => (s_in t).i_cnt0to3
        i_cnt3       := fun t => (s_in t).i_cnt3
        i_cnt7       := fun t => (s_in t).i_cnt7
        i_cnt11      := fun t => (s_in t).i_cnt11
        i_cnt12      := fun t => (s_in t).i_cnt12
        i_cnt_done   := fun t => (s_in t).i_cnt_done
        i_mem_op     := fun t => (s_in t).i_mem_op
        i_mtip       := fun t => (s_in t).i_mtip
        i_trap       := fun t => (s_in t).i_trap
        i_e_op       := fun t => (s_in t).i_e_op
        i_ebreak     := fun t => (s_in t).i_ebreak
        i_mem_cmd    := fun t => (s_in t).i_mem_cmd
        i_mstatus_en := fun t => (s_in t).i_mstatus_en
        i_mie_en     := fun t => (s_in t).i_mie_en
        i_mcause_en  := fun t => (s_in t).i_mcause_en
        i_csr_source := fun t => (s_in t).i_csr_source
        i_mret       := fun t => (s_in t).i_mret
        i_csr_d_sel  := fun t => (s_in t).i_csr_d_sel
        i_rf_csr_out := fun t => (s_in t).i_rf_csr_out
        i_csr_imm    := fun t => (s_in t).i_csr_imm
        i_rs1        := fun t => (s_in t).i_rs1 }
    let u := (serv_csr RESET_STRATEGY W).inst inp
    let g := (GoldenCases.ServCsr.serv_csr RESET_STRATEGY W).run s_in
    ∀ t : Nat,
      u.o_new_irq t = (g t).o_new_irq ∧
      u.o_csr_in t  = (g t).o_csr_in ∧
      u.o_q t       = (g t).o_q := by
  intro inp u g
  have h_st : ∀ t : Nat,
      always_posedge (csrSeqNext RESET_STRATEGY W inp) HasInitX.initX t =
      (GoldenCases.ServCsr.serv_csr RESET_STRATEGY W).stateStream s_in t := by
    intro t
    induction t with
    | zero => rfl
    | succ k ih =>
      simp only [always_posedge_succ, VModule.stateStream_succ, VModule.step]
      rw [ih]
      rfl
  intro t
  have ht := h_st t
  dsimp only [u, g, serv_csr, GoldenCases.ServCsr.serv_csr, VModule.run, VModule.mkSeq, VModule.out]
  simp only [assign, VVal.assignTo_self]
  rw [ht]
  exact ⟨rfl, rfl, rfl⟩

end ModuleCases.ServCsr
