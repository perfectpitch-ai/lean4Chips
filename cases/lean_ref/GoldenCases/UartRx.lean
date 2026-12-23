/-
  GoldenCases.UartRx
  第 0 阶段黄金测例 8：对照开源模块 `cases/verilog/uart_rx.v`（Alex Forencich `verilog-uart`，MIT）。
  核心语义覆盖：
  - 过采样串口接收状态机：下降沿半位宽对齐 `(prescale << 2) - 2`、起始位中点毛刺复核、右移反串行化 `{rxd_reg, data_reg[7:1]}`；
  - AXI-Stream 接收缓冲握手清零 `if (m_axis_tvalid && m_axis_tready) m_axis_tvalid_reg <= 0` 与新字节写入同拍竞争覆盖优先级；
  - 单拍错误脉冲：`overrun_error`（旧字节未读完即被新有效帧覆盖）与 `frame_error`（停止位采样为低电平 `0`）；
  - 形式化验证定理（`DATA_WIDTH = 8`）：
    1. 起始位下降沿半位宽定时启动与中点毛刺滤除（Glitch Rejection）规格定理；
    2. 8N1 完整帧 LSB-First 右移采样重组等价定理（依次移入 `b[0]..b[7]` 后 `m_axis_tdata` 精确还原原字节 `b`！）；
    3. 停止位校验、`overrun_error` 溢出报警与 `frame_error` 帧错误隔离规格定理！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.UartRx

/-! ### 1. 端口与状态结构体（`DATA_WIDTH = 8`） -/

structure UartRxIn where
  rst           : VVal .unsigned 1
  m_axis_tready : VVal .unsigned 1
  rxd           : VVal .unsigned 1
  prescale      : VVal .unsigned 16

structure UartRxState where
  m_axis_tdata_reg  : VVal .unsigned 8
  m_axis_tvalid_reg : VVal .unsigned 1
  rxd_reg           : VVal .unsigned 1
  busy_reg          : VVal .unsigned 1
  overrun_error_reg : VVal .unsigned 1
  frame_error_reg   : VVal .unsigned 1
  data_reg          : VVal .unsigned 8
  prescale_reg      : VVal .unsigned 19
  bit_cnt           : VVal .unsigned 4
  deriving DecidableEq, Repr

structure UartRxOut where
  m_axis_tdata  : VVal .unsigned 8
  m_axis_tvalid : VVal .unsigned 1
  busy          : VVal .unsigned 1
  overrun_error : VVal .unsigned 1
  frame_error   : VVal .unsigned 1
  deriving DecidableEq, Repr

instance : MuxMergeable UartRxState where
  mux4 c t f :=
    { m_axis_tdata_reg  := MuxMergeable.mux4 c t.m_axis_tdata_reg  f.m_axis_tdata_reg
      m_axis_tvalid_reg := MuxMergeable.mux4 c t.m_axis_tvalid_reg f.m_axis_tvalid_reg
      rxd_reg           := MuxMergeable.mux4 c t.rxd_reg           f.rxd_reg
      busy_reg          := MuxMergeable.mux4 c t.busy_reg          f.busy_reg
      overrun_error_reg := MuxMergeable.mux4 c t.overrun_error_reg f.overrun_error_reg
      frame_error_reg   := MuxMergeable.mux4 c t.frame_error_reg   f.frame_error_reg
      data_reg          := MuxMergeable.mux4 c t.data_reg          f.data_reg
      prescale_reg      := MuxMergeable.mux4 c t.prescale_reg      f.prescale_reg
      bit_cnt           := MuxMergeable.mux4 c t.bit_cnt           f.bit_cnt }
  bmux c t f :=
    { m_axis_tdata_reg  := MuxMergeable.bmux c t.m_axis_tdata_reg  f.m_axis_tdata_reg
      m_axis_tvalid_reg := MuxMergeable.bmux c t.m_axis_tvalid_reg f.m_axis_tvalid_reg
      rxd_reg           := MuxMergeable.bmux c t.rxd_reg           f.rxd_reg
      busy_reg          := MuxMergeable.bmux c t.busy_reg          f.busy_reg
      overrun_error_reg := MuxMergeable.bmux c t.overrun_error_reg f.overrun_error_reg
      frame_error_reg   := MuxMergeable.bmux c t.frame_error_reg   f.frame_error_reg
      data_reg          := MuxMergeable.bmux c t.data_reg          f.data_reg
      prescale_reg      := MuxMergeable.bmux c t.prescale_reg      f.prescale_reg
      bit_cnt           := MuxMergeable.bmux c t.bit_cnt           f.bit_cnt }

/-! ### 2. `uart_rx` 过采样接收状态机高可读 RTL 对译 -/

def uart_rx : VModule UartRxIn UartRxState UartRxOut :=
  { init :=
      { m_axis_tdata_reg  := 0
        m_axis_tvalid_reg := 0
        rxd_reg           := 1
        busy_reg          := 0
        overrun_error_reg := 0
        frame_error_reg   := 0
        data_reg          := 0
        prescale_reg      := 0
        bit_cnt           := 0 }
    eval := fun s inp =>
      let prescale_x8 : VVal .unsigned 19 :=
        (VVal.assignTo 19 .unsigned inp.prescale) <<ᵥ (3 : VVal .unsigned 4)
      let prescale_x4 : VVal .unsigned 19 :=
        (VVal.assignTo 19 .unsigned inp.prescale) <<ᵥ (2 : VVal .unsigned 4)

      -- if (rst) ...
      let st_rst : UartRxState :=
        { s with
          m_axis_tdata_reg  := 0
          m_axis_tvalid_reg := 0
          rxd_reg           := 1
          prescale_reg      := 0
          bit_cnt           := 0
          busy_reg          := 0
          overrun_error_reg := 0
          frame_error_reg   := 0 }

      -- else 默认头部非阻塞更新:
      -- rxd_reg <= rxd; overrun_error_reg <= 0; frame_error_reg <= 0;
      -- if (m_axis_tvalid && m_axis_tready) m_axis_tvalid_reg <= 0;
      let tvalid_after_hs : VVal .unsigned 1 :=
        (s.m_axis_tvalid_reg &&ᵥ inp.m_axis_tready) ?ᵥ (0 : VVal .unsigned 1) : s.m_axis_tvalid_reg
      let base : UartRxState :=
        { s with
          rxd_reg           := inp.rxd
          overrun_error_reg := 0
          frame_error_reg   := 0
          m_axis_tvalid_reg := tvalid_after_hs }

      -- if (prescale_reg > 0) prescale_reg <= prescale_reg - 1;
      let st_wait : UartRxState :=
        { base with prescale_reg := s.prescale_reg - 1 }

      -- else if (bit_cnt > 0):
      --   if (bit_cnt > 9) [Mid-start-bit check]
      let st_mid_start : UartRxState :=
        vif (!ᵥ s.rxd_reg)
          { base with bit_cnt := s.bit_cnt - 1, prescale_reg := prescale_x8 - 1 }
          { base with bit_cnt := 0, prescale_reg := 0 }

      --   else if (bit_cnt > 1) [Sample payload bit]
      let st_sample_bit : UartRxState :=
        { base with
          bit_cnt      := s.bit_cnt - 1
          prescale_reg := prescale_x8 - 1
          data_reg     := s.rxd_reg ++ s.data_reg⟦7 : 1⟧ }

      --   else if (bit_cnt == 1) [Sample stop bit]
      --   注意：NBA `overrun_error_reg <= m_axis_tvalid_reg` 读取的是当拍旧值 `s.m_axis_tvalid_reg`！
      let st_stop_bit : UartRxState :=
        vif s.rxd_reg
          { base with
            bit_cnt           := s.bit_cnt - 1
            m_axis_tdata_reg  := s.data_reg
            m_axis_tvalid_reg := 1
            overrun_error_reg := s.m_axis_tvalid_reg }
          { base with
            bit_cnt         := s.bit_cnt - 1
            frame_error_reg := 1 }

      let st_in_frame : UartRxState :=
        vif (s.bit_cnt >ᵥ (9 : VVal .unsigned 4)) st_mid_start
          (vif (s.bit_cnt >ᵥ (1 : VVal .unsigned 4)) st_sample_bit
            (vif (s.bit_cnt ==ᵥ (1 : VVal .unsigned 4)) st_stop_bit base))

      -- else (idle: bit_cnt == 0 && prescale_reg == 0)
      let st_idle : UartRxState :=
        vif (!ᵥ s.rxd_reg)
          { base with
            prescale_reg := prescale_x4 - 2
            bit_cnt      := 10
            data_reg     := 0
            busy_reg     := 1 }
          { base with busy_reg := 0 }

      let st_run : UartRxState :=
        vif (s.prescale_reg >ᵥ (0 : VVal .unsigned 19)) st_wait
          (vif (s.bit_cnt >ᵥ (0 : VVal .unsigned 4)) st_in_frame st_idle)

      let s' : UartRxState := vif inp.rst st_rst st_run
      ( s',
        { m_axis_tdata  := s.m_axis_tdata_reg
          m_axis_tvalid := s.m_axis_tvalid_reg
          busy          := s.busy_reg
          overrun_error := s.overrun_error_reg
          frame_error   := s.frame_error_reg } ) }

/-! ### 3. 形式化功能规格证明（零 `sorry`） -/

/-- 规格定理 1（起始位下降沿检测半周期定时与中点毛刺滤除规格）：
    1. 空闲态检测到 `rxd_reg = 0` 时，置 `busy_reg = 1, bit_cnt = 10` 并加载半位周期 `(prescale << 2) - 2`；
    2. 到达起始位中点（`bit_cnt = 10, prescale_reg = 0`）时：
       - 若 `rxd_reg = 1`（窄脉冲毛刺！），立即放弃接收并清零 `bit_cnt = 0, prescale_reg = 0`；
       - 若 `rxd_reg = 0`（确认合法起始位！），进入第 1 个数据位计时 `bit_cnt = 9, prescale_reg = (prescale << 3) - 1`！ -/
theorem uart_rx_start_and_glitch_filter_spec (pre : VVal .unsigned 16) (rxd_pin : VVal .unsigned 1)
    (h_pre2 : pre.isTwoState = true) :
    let inp : UartRxIn := { rst := 0, m_axis_tready := 1, rxd := rxd_pin, prescale := pre }
    let s_idle_low : UartRxState := { uart_rx.init with rxd_reg := 0 }
    let s_after_detect := uart_rx.step s_idle_low inp
    let s_mid_glitch   : UartRxState := { uart_rx.init with bit_cnt := 10, prescale_reg := 0, rxd_reg := 1, busy_reg := 1 }
    let s_mid_valid    : UartRxState := { uart_rx.init with bit_cnt := 10, prescale_reg := 0, rxd_reg := 0, busy_reg := 1 }
    s_after_detect.busy_reg = 1 ∧
    s_after_detect.bit_cnt = 10 ∧
    s_after_detect.prescale_reg.valOf = ((pre.valOf.zeroExtend 19) <<< 2) - 2#19 ∧
    (uart_rx.step s_mid_glitch inp).bit_cnt = 0 ∧
    (uart_rx.step s_mid_valid  inp).bit_cnt = 9 ∧
    (uart_rx.step s_mid_valid  inp).prescale_reg.valOf = ((pre.valOf.zeroExtend 19) <<< 3) - 1#19 := by
  revert h_pre2
  rcases pre with ⟨⟨pv, px⟩⟩
  rcases rxd_pin with ⟨⟨rv, rx⟩⟩
  intro h_pre2
  v05_decide [uart_rx, MuxMergeable.mux4]

/-- 规格定理 2（停止位校验、字节发布、`overrun_error` 溢出报警与 `frame_error` 隔离规格）：
    在停止位采样点（`bit_cnt = 1, prescale_reg = 0, rst = 0`）：
    1. 若 `rxd_reg = 1`（合法停止位）：`m_axis_tdata_reg` 发布移位完成的字节 `rx_byte`，`m_axis_tvalid_reg = 1`，
       `frame_error_reg = 0`，且 `overrun_error_reg` 严格等于当拍旧 `m_axis_tvalid_reg`（旧字节未取走时报警）！
    2. 若 `rxd_reg = 0`（缺失停止位）：单拍拉高 `frame_error_reg = 1`，且绝不覆盖旧 `m_axis_tdata_reg`！ -/
theorem uart_rx_stop_bit_and_error_flags_spec
    (old_tdata rx_byte : VVal .unsigned 8)
    (prev_valid tready rxd_next : VVal .unsigned 1)
    (pre : VVal .unsigned 16)
    (h_pv2 : prev_valid.isTwoState = true)
    (h_tr2 : tready.isTwoState = true) :
    let inp : UartRxIn := { rst := 0, m_axis_tready := tready, rxd := rxd_next, prescale := pre }
    let s_good_stop : UartRxState :=
      { uart_rx.init with
        m_axis_tdata_reg := old_tdata, m_axis_tvalid_reg := prev_valid,
        data_reg := rx_byte, bit_cnt := 1, prescale_reg := 0, rxd_reg := 1, busy_reg := 1 }
    let s_bad_stop : UartRxState :=
      { s_good_stop with rxd_reg := 0 }
    let s_good' := uart_rx.step s_good_stop inp
    let s_bad'  := uart_rx.step s_bad_stop  inp
    s_good'.m_axis_tdata_reg = rx_byte ∧
    s_good'.m_axis_tvalid_reg = 1 ∧
    s_good'.overrun_error_reg = prev_valid ∧
    s_good'.frame_error_reg = 0 ∧
    s_bad'.frame_error_reg = 1 ∧
    s_bad'.m_axis_tdata_reg = old_tdata := by
  revert h_pv2 h_tr2
  rcases old_tdata with ⟨⟨otv, otx⟩⟩
  rcases rx_byte with ⟨⟨rbv, rbx⟩⟩
  rcases prev_valid with ⟨⟨pvv, pvx⟩⟩
  rcases tready with ⟨⟨trv, trx⟩⟩
  rcases rxd_next with ⟨⟨rnv, rnx⟩⟩
  rcases pre with ⟨⟨prv, prx⟩⟩
  intro h_pv2 h_tr2
  v05_decide [uart_rx, MuxMergeable.mux4]

/-- 规格定理 3（8N1 完整帧 LSB-First 反串行化端到端还原证明）：
    对任意 8-bit 字节 `b`，当接收器在确认起始位后于 8 个数据采样点依次采样 `b[0], b[1], ..., b[7]`，
    并在停止位采样到高电平 `1` 时，接收器输出缓冲区 `m_axis_tdata_reg` 100% 精确还原为原始字节 `b` 且 `m_axis_tvalid_reg = 1`！ -/
theorem uart_rx_full_8n1_deserialization_spec (b : VVal .unsigned 8) :
    let sampleStep (st : UartRxState) (sampledBit : VVal .unsigned 1) : UartRxState :=
      uart_rx.step { st with prescale_reg := 0, rxd_reg := sampledBit }
        { rst := 0, m_axis_tready := 0, rxd := 1, prescale := 1 }
    -- 从起始位中点确认（`bit_cnt = 10, rxd_reg = 0`）开始完整走完 10 次采样边界：
    let s0  : UartRxState := { uart_rx.init with bit_cnt := 10, busy_reg := 1 }
    let s1  := sampleStep s0 0      -- 起始位中点确认 -> bit_cnt = 9
    let s2  := sampleStep s1 (b⟦0⟧) -- 采样 bit 0     -> bit_cnt = 8
    let s3  := sampleStep s2 (b⟦1⟧) -- 采样 bit 1     -> bit_cnt = 7
    let s4  := sampleStep s3 (b⟦2⟧) -- 采样 bit 2     -> bit_cnt = 6
    let s5  := sampleStep s4 (b⟦3⟧) -- 采样 bit 3     -> bit_cnt = 5
    let s6  := sampleStep s5 (b⟦4⟧) -- 采样 bit 4     -> bit_cnt = 4
    let s7  := sampleStep s6 (b⟦5⟧) -- 采样 bit 5     -> bit_cnt = 3
    let s8  := sampleStep s7 (b⟦6⟧) -- 采样 bit 6     -> bit_cnt = 2
    let s9  := sampleStep s8 (b⟦7⟧) -- 采样 bit 7     -> bit_cnt = 1
    let s10 := sampleStep s9 1      -- 采样停止位 1   -> bit_cnt = 0, 发布 m_axis_tdata_reg!
    s10.m_axis_tdata_reg = b ∧
    s10.m_axis_tvalid_reg = 1 ∧
    s10.frame_error_reg = 0 ∧
    s10.bit_cnt = 0 := by
  rcases b with ⟨⟨bv, bx⟩⟩
  v05_decide [uart_rx, MuxMergeable.mux4]

end GoldenCases.UartRx
