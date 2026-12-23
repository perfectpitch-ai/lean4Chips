/-
  GoldenCases.UartTx
  第 0 阶段黄金测例 7：对照开源模块 `cases/verilog/uart_tx.v`（Alex Forencich `verilog-uart`，MIT）。
  核心语义覆盖：
  - 单进程多级状态机（Idle 握手 → Start Bit → `DATA_WIDTH` 数据位 LSB-First 移位 → Stop Bit）；
  - IEEE 1364-2005 上下文扩展移位 `(prescale << 3) - 1`（16 位 `prescale` 在 19 位 `prescale_reg` 赋值上下文中不丢高 3 位！）；
  - 非阻塞赋值同块旧值读取覆盖 `s_axis_tready_reg <= 1; if (s_axis_tvalid) s_axis_tready_reg <= !s_axis_tready_reg;`；
  - 左值拼接解构移位 `{data_reg, txd_reg} <= {1'b0, data_reg};`；
  - 形式化验证定理（`DATA_WIDTH = 8`）：
    1. 复位空闲安全态（`txd = 1, busy = 0, tready = 0`）与握手装帧起始位规格（装入 `{1'b1, payload}`、拉低起始位 `txd = 0`、置 `busy = 1, bit_cnt = 9`）；
    2. 波特率分频倒计时保持不变式（`prescale_reg > 0` 时 `txd`、`data_reg`、`bit_cnt` 严格保持且 `prescale_reg` 递减 1）；
    3. 8N1 完整帧逐位 LSB-First 串行输出与停止位收尾端到端规格定理！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.UartTx

/-! ### 1. 端口与状态结构体（`DATA_WIDTH = 8`） -/

structure UartTxIn where
  rst           : VVal .unsigned 1
  s_axis_tdata  : VVal .unsigned 8
  s_axis_tvalid : VVal .unsigned 1
  prescale      : VVal .unsigned 16

structure UartTxState where
  s_axis_tready_reg : VVal .unsigned 1
  txd_reg           : VVal .unsigned 1
  busy_reg          : VVal .unsigned 1
  data_reg          : VVal .unsigned 9  -- `reg [DATA_WIDTH:0] data_reg` (MSB 存放停止位 1)
  prescale_reg      : VVal .unsigned 19 -- `reg [18:0] prescale_reg`
  bit_cnt           : VVal .unsigned 4  -- `reg [3:0] bit_cnt`
  deriving DecidableEq, Repr

structure UartTxOut where
  s_axis_tready : VVal .unsigned 1
  txd           : VVal .unsigned 1
  busy          : VVal .unsigned 1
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

/-! ### 2. `uart_tx` 单进程状态机高可读 RTL 对译 -/

def uart_tx : VModule UartTxIn UartTxState UartTxOut :=
  { init :=
      { s_axis_tready_reg := 0
        txd_reg           := 1
        busy_reg          := 0
        data_reg          := 0
        prescale_reg      := 0
        bit_cnt           := 0 }
    eval := fun s inp =>
      -- IEEE 1364-2005 上下文位宽对齐：(prescale << 3) 在 19-bit 目标上下文下保留完整 19 位
      let prescale_x8 : VVal .unsigned 19 :=
        (VVal.assignTo 19 .unsigned inp.prescale) <<ᵥ (3 : VVal .unsigned 4)

      -- 分支 1: if (rst)
      let st_rst : UartTxState :=
        { s with
          s_axis_tready_reg := 0
          txd_reg           := 1
          prescale_reg      := 0
          bit_cnt           := 0
          busy_reg          := 0 }

      -- 分支 2.1: if (prescale_reg > 0)
      let st_wait : UartTxState :=
        { s with
          s_axis_tready_reg := 0
          prescale_reg      := s.prescale_reg - 1 }

      -- 分支 2.2: else if (bit_cnt == 0)
      let st_idle_no_val : UartTxState :=
        { s with
          s_axis_tready_reg := 1
          busy_reg          := 0 }
      let st_idle_start : UartTxState :=
        { s with
          s_axis_tready_reg := !ᵥ s.s_axis_tready_reg
          prescale_reg      := prescale_x8 - 1
          bit_cnt           := 9
          data_reg          := (1 : VVal .unsigned 1) ++ inp.s_axis_tdata
          txd_reg           := 0
          busy_reg          := 1 }
      let st_idle : UartTxState := vif inp.s_axis_tvalid st_idle_start st_idle_no_val

      -- 分支 2.3: else (bit_cnt != 0)
      -- if (bit_cnt > 1) { bit_cnt <= bit_cnt - 1; prescale_reg <= (prescale << 3) - 1; {data_reg, txd_reg} <= {1'b0, data_reg}; }
      let (shifted_data, shifted_txd) := VVal.splitHiLo 9 1 ((0 : VVal .unsigned 1) ++ s.data_reg)
      let st_shift : UartTxState :=
        { s with
          bit_cnt      := s.bit_cnt - 1
          prescale_reg := prescale_x8 - 1
          data_reg     := shifted_data
          txd_reg      := shifted_txd }

      -- else if (bit_cnt == 1) { bit_cnt <= bit_cnt - 1; prescale_reg <= (prescale << 3); txd_reg <= 1; }
      let st_stop : UartTxState :=
        { s with
          bit_cnt      := s.bit_cnt - 1
          prescale_reg := prescale_x8
          txd_reg      := 1 }

      let st_active : UartTxState :=
        vif (s.bit_cnt >ᵥ (1 : VVal .unsigned 4)) st_shift
          (vif (s.bit_cnt ==ᵥ (1 : VVal .unsigned 4)) st_stop s)

      let st_run : UartTxState :=
        vif (s.prescale_reg >ᵥ (0 : VVal .unsigned 19)) st_wait
          (vif (s.bit_cnt ==ᵥ (0 : VVal .unsigned 4)) st_idle st_active)

      let s' : UartTxState := vif inp.rst st_rst st_run
      ( s',
        { s_axis_tready := s.s_axis_tready_reg
          txd           := s.txd_reg
          busy          := s.busy_reg } ) }

/-! ### 3. 形式化功能规格证明（零 `sorry`） -/

/-- 规格定理 1（握手装帧与起始位发射精确规格）：
    当发送器处于就绪空闲态（`prescale_reg = 0, bit_cnt = 0, s_axis_tready_reg = 1`）且收到有效字节 `payload`（`rst = 0, tvalid = 1`）时：
    下一拍立即拉低串行线发出起始位 `txd_reg = 0`，拉低 `tready = 0`、置忙 `busy = 1`，
    并将 `{1'b1(停止位), payload}` 装入 9-bit 移位寄存器、置 `bit_cnt = 9, prescale_reg = (prescale << 3) - 1`！ -/
theorem uart_tx_handshake_start_spec
    (txd0 busy0 : VVal .unsigned 1)
    (d0 : VVal .unsigned 9)
    (payload : VVal .unsigned 8)
    (pre : VVal .unsigned 16)
    (h_pre2 : pre.isTwoState = true) :
    let s : UartTxState :=
      { s_axis_tready_reg := 1, txd_reg := txd0, busy_reg := busy0,
        data_reg := d0, prescale_reg := 0, bit_cnt := 0 }
    let inp : UartTxIn :=
      { rst := 0, s_axis_tdata := payload, s_axis_tvalid := 1, prescale := pre }
    let s' := uart_tx.step s inp
    s'.txd_reg = 0 ∧
    s'.busy_reg = 1 ∧
    s'.s_axis_tready_reg = 0 ∧
    s'.bit_cnt = 9 ∧
    s'.data_reg = ((1 : VVal .unsigned 1) ++ payload) ∧
    s'.prescale_reg.valOf = ((pre.valOf.zeroExtend 19) <<< 3) - 1#19 := by
  revert h_pre2
  rcases pre with ⟨⟨pv, px⟩⟩
  rcases payload with ⟨⟨bv, bx⟩⟩
  rcases txd0 with ⟨⟨tv, tx⟩⟩
  rcases busy0 with ⟨⟨bsv, bsx⟩⟩
  rcases d0 with ⟨⟨dv, dx⟩⟩
  intro h_pre2
  v05_decide [uart_tx, MuxMergeable.mux4]

/-- 规格定理 2（波特率周期内倒计时保持不变式）：
    在任意分频等待拍（`rst = 0, prescale_reg > 0`），`txd_reg`、`data_reg`、`bit_cnt`、`busy_reg` 均严格保持不变，
    `s_axis_tready_reg` 置 `0`，且 `prescale_reg` 精确递减 `1`！ -/
theorem uart_tx_prescale_countdown_spec (s : UartTxState) (inp : UartTxIn)
    (h_nrst : inp.rst = 0)
    (h_pre2 : s.prescale_reg.isTwoState = true)
    (h_pos  : s.prescale_reg.valOf > 0#19) :
    let s' := uart_tx.step s inp
    s'.txd_reg = s.txd_reg ∧
    s'.data_reg = s.data_reg ∧
    s'.bit_cnt = s.bit_cnt ∧
    s'.busy_reg = s.busy_reg ∧
    s'.s_axis_tready_reg = 0 ∧
    s'.prescale_reg = s.prescale_reg - 1 := by
  revert h_pre2 h_pos
  rcases s with ⟨rdy, txd, bsy, dreg, ⟨⟨prv, prx⟩⟩, bcnt⟩
  revert h_nrst
  rcases inp with ⟨rst, tdata, tval, pre⟩
  intro h_nrst h_pre2 h_pos
  subst h_nrst
  v05_decide [uart_tx, MuxMergeable.mux4]

/-- 规格定理 3（8N1 完整帧端到端 LSB-First 逐位串行化与停止位恢复证明）：
    对任意 8-bit 符号字节 `b`（以每个波特率位边界采样拍推进：装帧拍 `s1`，随后 8 个数据位边界拍 `s2..s9` 与停止位边界拍 `s10`）：
    - `s1` 输出起始位 `0`；
    - `s2..s9` 依次在 `txd` 上输出 `b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]`（严格 LSB-First！）；
    - `s10`（经由停止位收尾状态 `bit_cnt = 1`）将 `txd` 恢复为空闲高电平停止位 `1` 且 `bit_cnt = 0`！ -/
theorem uart_tx_full_8n1_frame_serialization_spec (b : VVal .unsigned 8) :
    let s0 : UartTxState :=
      { s_axis_tready_reg := 1, txd_reg := 1, busy_reg := 0,
        data_reg := 0, prescale_reg := 0, bit_cnt := 0 }
    let startIn : UartTxIn := { rst := 0, s_axis_tdata := b, s_axis_tvalid := 1, prescale := 0 }
    -- 位边界推进输入（`prescale_reg` 已倒数归零时推进至下一位；此处令 `prescale = 0` 并模拟每次倒数归零后的边界态）
    let tickBoundary (st : UartTxState) : UartTxState :=
      uart_tx.step { st with prescale_reg := 0 } { rst := 0, s_axis_tdata := 0, s_axis_tvalid := 0, prescale := 1 }
    let s1  := uart_tx.step s0 startIn
    let s2  := tickBoundary s1
    let s3  := tickBoundary s2
    let s4  := tickBoundary s3
    let s5  := tickBoundary s4
    let s6  := tickBoundary s5
    let s7  := tickBoundary s6
    let s8  := tickBoundary s7
    let s9  := tickBoundary s8
    let s10 := tickBoundary s9
    let s11 := tickBoundary s10
    s1.txd_reg  = 0    ∧
    s2.txd_reg  = b⟦0⟧ ∧
    s3.txd_reg  = b⟦1⟧ ∧
    s4.txd_reg  = b⟦2⟧ ∧
    s5.txd_reg  = b⟦3⟧ ∧
    s6.txd_reg  = b⟦4⟧ ∧
    s7.txd_reg  = b⟦5⟧ ∧
    s8.txd_reg  = b⟦6⟧ ∧
    s9.txd_reg  = b⟦7⟧ ∧
    s10.txd_reg = 1    ∧
    s11.txd_reg = 1    ∧
    s11.bit_cnt = 0 := by
  rcases b with ⟨⟨bv, bx⟩⟩
  v05_decide [uart_tx, MuxMergeable.mux4]

end GoldenCases.UartTx
