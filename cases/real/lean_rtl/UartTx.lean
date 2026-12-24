/-
  ModuleCases.UartTx
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 7：
  对照 `cases/real/rtl/uart_tx.v`。

  自顶向下调用链核验：
  - 顶层：`def uart_tx : Module UartTxIn UartTxOut`；
  - 端口层：`UartTxIn` 与 `UartTxOut` 全字段均为原名 `wire` 信号；
  - 内部逻辑层：
    • `always_posedge`（携带声明初值 `txd_reg = 1`，其余为 `0`）驱动全部 6 路原名 `reg` 信号；
    • 3 条 `assign` 语句将 `s_axis_tready_reg`、`txd_reg`、`busy_reg` 驱动至输出 `wire`。
-/
import Verilog05.Prelude

open Verilog05

namespace ModuleCases.UartTx

structure UartTxState where
  s_axis_tready_reg : VVal .unsigned 1
  txd_reg           : VVal .unsigned 1
  busy_reg          : VVal .unsigned 1
  data_reg          : VVal .unsigned 9
  prescale_reg      : VVal .unsigned 19
  bit_cnt           : VVal .unsigned 4
  deriving DecidableEq, Repr

instance : MuxMergeable UartTxState where
  mux4 c t f :=
    { s_axis_tready_reg := MuxMergeable.mux4 c t.s_axis_tready_reg f.s_axis_tready_reg
      txd_reg           := MuxMergeable.mux4 c t.txd_reg           f.txd_reg
      busy_reg          := MuxMergeable.mux4 c t.busy_reg          f.busy_reg
      data_reg          := MuxMergeable.mux4 c t.data_reg          f.data_reg
      prescale_reg      := MuxMergeable.mux4 c t.prescale_reg      f.prescale_reg
      bit_cnt           := MuxMergeable.mux4 c t.bit_cnt           f.bit_cnt }
  bmux c t f :=
    { s_axis_tready_reg := MuxMergeable.bmux c t.s_axis_tready_reg f.s_axis_tready_reg
      txd_reg           := MuxMergeable.bmux c t.txd_reg           f.txd_reg
      busy_reg          := MuxMergeable.bmux c t.busy_reg          f.busy_reg
      data_reg          := MuxMergeable.bmux c t.data_reg          f.data_reg
      prescale_reg      := MuxMergeable.bmux c t.prescale_reg      f.prescale_reg
      bit_cnt           := MuxMergeable.bmux c t.bit_cnt           f.bit_cnt }

/-! ### 1. 原名信号级端口定义 -/

structure UartTxIn where
  rst           : wire 1
  s_axis_tdata  : wire 8
  s_axis_tvalid : wire 1
  prescale      : wire 16

structure UartTxOut where
  s_axis_tready : wire 1
  txd           : wire 1
  busy          : wire 1

/-! ### 2. 以 `Module` + `always_posedge` + `reg` + `assign` 构建的 `uart_tx` -/

instance : HasInitX UartTxState where
  initX :=
    { s_axis_tready_reg := HasInitX.initX
      txd_reg           := HasInitX.initX
      busy_reg          := HasInitX.initX
      data_reg          := HasInitX.initX
      prescale_reg      := HasInitX.initX
      bit_cnt           := HasInitX.initX }

/-- `uart_tx` 声明初值与时序推进核（供 `always_posedge` 调用）。 -/
@[simp] def uartTxDeclInit : UartTxState :=
  { s_axis_tready_reg := 0, txd_reg := 1, busy_reg := 0,
    data_reg := 0, prescale_reg := 0, bit_cnt := 0 }

@[simp] def uartTxSeqNext (inp : UartTxIn) (t : Nat) (s : UartTxState) : UartTxState :=
  -- 1. 上下文位宽拉伸：`(prescale << 3)` 左端目标寄存器为 19 位，须先扩展至 19 位再左移 3 位
  let prescale_x8 : VVal .unsigned 19 :=
    (VVal.assignTo 19 .unsigned (inp.prescale t)) <<ᵥ (3 : VVal .unsigned 4)
  -- 2. 同步复位分支（`data_reg` 无复位语句，保持旧值）
  let st_rst : UartTxState :=
    { s with s_axis_tready_reg := 0, txd_reg := 1, prescale_reg := 0, bit_cnt := 0, busy_reg := 0 }
  -- 3. 波特率分频倒计时分支（`prescale_reg > 0`）
  let st_wait : UartTxState :=
    { s with s_axis_tready_reg := 0, prescale_reg := s.prescale_reg - 1 }
  -- 4. 空闲等待与 AXI-Stream 握手装载起始位分支（`prescale_reg == 0 && bit_cnt == 0`）
  let st_idle_no_val : UartTxState :=
    { s with s_axis_tready_reg := 1, busy_reg := 0 }
  let st_idle_start : UartTxState :=
    { s with
      s_axis_tready_reg := !ᵥ s.s_axis_tready_reg
      prescale_reg      := prescale_x8 - 1
      bit_cnt           := 9
      data_reg          := (1 : VVal .unsigned 1) ++ (inp.s_axis_tdata t)
      txd_reg           := 0
      busy_reg          := 1 }
  let st_idle : UartTxState := vif (inp.s_axis_tvalid t) st_idle_start st_idle_no_val
  -- 5. 数据位 LSB-First 移位发射与停止位收尾分支（`{data_reg, txd_reg} <= {1'b0, data_reg}`）
  let (shifted_data, shifted_txd) := VVal.splitHiLo 9 1 ((0 : VVal .unsigned 1) ++ s.data_reg)
  let st_shift : UartTxState :=
    { s with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8 - 1, data_reg := shifted_data, txd_reg := shifted_txd }
  let st_stop : UartTxState :=
    { s with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8, txd_reg := 1 }
  let st_active : UartTxState :=
    vif (s.bit_cnt >ᵥ (1 : VVal .unsigned 4)) st_shift
      (vif (s.bit_cnt ==ᵥ (1 : VVal .unsigned 4)) st_stop s)
  let st_run : UartTxState :=
    vif (s.prescale_reg >ᵥ (0 : VVal .unsigned 19)) st_wait
      (vif (s.bit_cnt ==ᵥ (0 : VVal .unsigned 4)) st_idle st_active)
  vif (inp.rst t) st_rst st_run

def uart_tx : Module UartTxIn UartTxOut :=
  Module.mk fun inp =>
    -- [Seq] 对照 `always @(posedge clk)` 单进程状态机
    let seq_regs : Signal UartTxState :=
      always_posedge (uartTxSeqNext inp) uartTxDeclInit

    -- 投影出与 Verilog 声明一一对应的 6 路原名 `reg` 信号
    let s_axis_tready_reg : reg 1  := fun t => (seq_regs t).s_axis_tready_reg
    let txd_reg           : reg 1  := fun t => (seq_regs t).txd_reg
    let busy_reg          : reg 1  := fun t => (seq_regs t).busy_reg
    let _data_reg         : reg 9  := fun t => (seq_regs t).data_reg
    let _prescale_reg     : reg 19 := fun t => (seq_regs t).prescale_reg
    let _bit_cnt          : reg 4  := fun t => (seq_regs t).bit_cnt

    -- [Comb Outputs] 对照 3 条输出 `assign` 语句
    let s_axis_tready : wire 1 := assign s_axis_tready_reg
    let txd           : wire 1 := assign txd_reg
    let busy          : wire 1 := assign busy_reg
    { s_axis_tready, txd, busy }

/-! ### 3. 基于 `Module` 端口信号流的跨周期形式化规格证明与 Golden 等价证明（零 `sorry`） -/

/-- 定理 1（跨 4 拍黑盒信号级握手与起始位发射协议定理）：
    对任意起始周期 `t`：
    - 第 `t` 拍：`rst = 1` 同步复位；
    - 第 `t + 1` 拍：`rst = 0, tvalid = 0`（输出 `txd = 1, busy = 0, tready = 0`，准备就绪）；
    - 第 `t + 2` 拍：`rst = 0, tvalid = 1`（输出 `tready = 1` 完成 AXI-Stream 握手，装入 `tdata`）；
    则到第 `t + 3` 拍，输出线网精确拉低串行线发射起始位 `txd = 0`、置忙 `busy = 1` 并撤回 `tready = 0`！ -/
theorem uart_tx_mod_reset_handshake_start_temporal_spec (inp : UartTxIn) (t : Nat)
    (h_r0 : inp.rst t = 1)
    (h_r1 : inp.rst (t + 1) = 0) (h_v1 : inp.s_axis_tvalid (t + 1) = 0)
    (h_r2 : inp.rst (t + 2) = 0) (h_v2 : inp.s_axis_tvalid (t + 2) = 1) :
    let u := Module.instantiate "u_tx" uart_tx inp
    u.txd           (t + 1) = 1 ∧
    u.busy          (t + 1) = 0 ∧
    u.s_axis_tready (t + 2) = 1 ∧
    u.txd           (t + 2) = 1 ∧
    u.txd           (t + 3) = 0 ∧
    u.busy          (t + 3) = 1 ∧
    u.s_axis_tready (t + 3) = 0 := by
  -- 逐拍快照折叠证明（与 `UartRx` 同构，避免 3 拍 6 寄存器 `MuxMergeable` 符号树一次展开引起 SAT 规模膨胀）：
  let regs := always_posedge (uartTxSeqNext inp) uartTxDeclInit
  -- 第 1 步（`t → t + 1`）：第 `t` 拍 `rst = 1`，除未复位的 `data_reg` 外其余 5 路控制寄存器全部收敛至声明初态常量
  have h1 : regs (t + 1) = { uartTxDeclInit with data_reg := (regs t).data_reg } := by
    change uartTxSeqNext inp t (regs t) = _
    generalize regs t = s0
    dsimp only [uartTxSeqNext]
    rw [h_r0]
    generalize inp.prescale t = p0
    generalize inp.s_axis_tdata t = d0
    generalize inp.s_axis_tvalid t = v0
    rcases s0 with ⟨rdy, tx, bs, dr, pr, bc⟩
    v05_decide [MuxMergeable.mux4]
  -- 第 2 步（`t + 1 → t + 2`）：`rst = 0, tvalid = 0`，处于空闲等待态，拉高 `s_axis_tready_reg = 1`
  have h2 : regs (t + 2) = { uartTxDeclInit with s_axis_tready_reg := 1, data_reg := (regs t).data_reg } := by
    dsimp only [regs]
    rw [always_posedge_succ]
    change uartTxSeqNext inp (t + 1) (regs (t + 1)) = _
    rw [h1]
    dsimp only [uartTxSeqNext]
    rw [h_r1, h_v1]
    generalize (regs t).data_reg = dr0
    generalize inp.prescale (t + 1) = p1
    generalize inp.s_axis_tdata (t + 1) = d1
    rcases dr0 with ⟨⟨dv, dx⟩⟩
    rcases p1  with ⟨⟨pv, px⟩⟩
    rcases d1  with ⟨⟨d1v, d1x⟩⟩
    v05_decide [MuxMergeable.mux4]
  -- 第 3 步（`t + 2 → t + 3`）：`rst = 0, tvalid = 1` 且 `s_axis_tready_reg = 1`，握手成功并发射起始位 `txd_reg = 0`、置忙 `busy_reg = 1`、翻转 `s_axis_tready_reg = 0`
  have h3 : (regs (t + 3)).txd_reg = 0 ∧ (regs (t + 3)).busy_reg = 1 ∧ (regs (t + 3)).s_axis_tready_reg = 0 := by
    dsimp only [regs]
    rw [always_posedge_succ]
    change (uartTxSeqNext inp (t + 2) (regs (t + 2))).txd_reg = 0 ∧
           (uartTxSeqNext inp (t + 2) (regs (t + 2))).busy_reg = 1 ∧
           (uartTxSeqNext inp (t + 2) (regs (t + 2))).s_axis_tready_reg = 0
    rw [h2]
    dsimp only [uartTxSeqNext]
    rw [h_r2, h_v2]
    generalize (regs t).data_reg = dr0
    generalize inp.prescale (t + 2) = p2
    generalize inp.s_axis_tdata (t + 2) = d2
    rcases p2 with ⟨⟨pv, px⟩⟩
    rcases d2 with ⟨⟨d2v, d2x⟩⟩
    v05_decide [MuxMergeable.mux4]
  -- 第 4 步：通过输出 `assign` 线网投射合并三拍黑盒端口断言
  dsimp only [Module.instantiate, uart_tx]
  simp only [assign, VVal.assignTo_self]
  change (regs (t + 1)).txd_reg = 1 ∧
         (regs (t + 1)).busy_reg = 0 ∧
         (regs (t + 2)).s_axis_tready_reg = 1 ∧
         (regs (t + 2)).txd_reg = 1 ∧
         (regs (t + 3)).txd_reg = 0 ∧
         (regs (t + 3)).busy_reg = 1 ∧
         (regs (t + 3)).s_axis_tready_reg = 0
  rw [h1, h2]
  exact ⟨rfl, rfl, rfl, rfl, h3.1, h3.2.1, h3.2.2⟩

end ModuleCases.UartTx
