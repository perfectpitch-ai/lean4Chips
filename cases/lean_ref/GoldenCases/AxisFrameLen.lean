/-
  GoldenCases.AxisFrameLen
  第 0 阶段黄金测例 6：对照开源模块 `cases/verilog/axis_frame_len.v`（Alex Forencich `verilog-axis`，MIT）。
  核心语义覆盖：
  - 标准双进程（Two-Process）RTL 模式：`always @*` 计算 `*_next` + `always @(posedge clk)` 更新 `*_reg`；
  - 过程块内有界静态 `for (i = 0; i <= KEEP_WIDTH; i = i + 1)` 循环与 32 位有符号 `integer` 变量（`i`, `bit_cnt`）；
  - 温度计编码字节有效掩码 `monitor_axis_tkeep == ({KEEP_WIDTH{1'b1}}) >> (KEEP_WIDTH - i)` 计数；
  - 形式化验证定理（以标准 32-bit 总线 `DATA_WIDTH = 32, KEEP_WIDTH = 4, LEN_WIDTH = 16` 为例）：
    1. 帧内有效拍温度计字节精确累加规格：覆盖 `4'b0000 ↦ +0` 至 `4'b1111 ↦ +4` 全部 5 种 AXI-Stream 合法字节掩码及 `tlast` 脉冲触发；
    2. 帧尾报告后次拍自动清零与零气泡背靠背（Back-to-Back）新帧首拍无缝累加规格！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.AxisFrameLen

/-! ### 1. 端口与寄存器状态结构体 -/

structure FrameLenIn (KEEP_WIDTH : parameter := 4) where
  rst                 : VVal .unsigned 1
  monitor_axis_tkeep  : VVal .unsigned KEEP_WIDTH
  monitor_axis_tvalid : VVal .unsigned 1
  monitor_axis_tready : VVal .unsigned 1
  monitor_axis_tlast  : VVal .unsigned 1

structure FrameLenState (LEN_WIDTH : parameter := 16) where
  frame_len_reg       : VVal .unsigned LEN_WIDTH
  frame_len_valid_reg : VVal .unsigned 1
  deriving DecidableEq, Repr

instance {LEN_WIDTH : Nat} : HasInitX (FrameLenState LEN_WIDTH) where
  initX := { frame_len_reg := HasInitX.initX, frame_len_valid_reg := HasInitX.initX }

structure FrameLenOut (LEN_WIDTH : parameter := 16) where
  frame_len       : VVal .unsigned LEN_WIDTH
  frame_len_valid : VVal .unsigned 1
  deriving DecidableEq, Repr

/-! ### 2. `axis_frame_len` 双进程 RTL 高可读对译 -/

def axis_frame_len
    (DATA_WIDTH  : parameter := 32)
    (KEEP_ENABLE : parameter Bool := (DATA_WIDTH > 8))
    (KEEP_WIDTH  : parameter := (DATA_WIDTH + 7) / 8)
    (LEN_WIDTH   : parameter := 16) :
    VModule (FrameLenIn KEEP_WIDTH) (FrameLenState LEN_WIDTH) (FrameLenOut LEN_WIDTH) :=
  -- 对照声明初值: reg [LEN_WIDTH-1:0] frame_len_reg = 0; reg frame_len_valid_reg = 1'b0;
  { init := { frame_len_reg := 0, frame_len_valid_reg := 0 }
    eval := fun s inp =>
      -- ==================== [Comb Process] always @* ====================
      -- frame_len_next = frame_len_reg; frame_len_valid_next = 1'b0;
      let fl_next0  : VVal .unsigned LEN_WIDTH := s.frame_len_reg
      let flv_next0 : VVal .unsigned 1         := 0

      -- if (frame_len_valid_reg) frame_len_next = 0;
      let fl_next1 : VVal .unsigned LEN_WIDTH :=
        s.frame_len_valid_reg ?ᵥ (0 : VVal .unsigned LEN_WIDTH) : fl_next0

      -- if (monitor_axis_tready && monitor_axis_tvalid) begin ... end
      let beat_fire : VVal .unsigned 1 := inp.monitor_axis_tready &&ᵥ inp.monitor_axis_tvalid

      -- if (monitor_axis_tlast) frame_len_valid_next = 1'b1;
      let flv_on_fire : VVal .unsigned 1 :=
        inp.monitor_axis_tlast ?ᵥ (1 : VVal .unsigned 1) : flv_next0

      -- if (KEEP_ENABLE) begin
      --   bit_cnt = 0;
      --   for (i = 0; i <= KEEP_WIDTH; i = i + 1)
      --     if (monitor_axis_tkeep == ({KEEP_WIDTH{1'b1}}) >> (KEEP_WIDTH - i)) bit_cnt = i;
      --   frame_len_next = frame_len_next + bit_cnt;
      -- end else frame_len_next = frame_len_next + 1;
      let kw_int   : integer := VVal.ofInt 32 .signed (Int.ofNat KEEP_WIDTH)
      let all_ones : VVal .unsigned KEEP_WIDTH := VVal.allOnes KEEP_WIDTH .unsigned
      let bit_cnt  : integer :=
        vfor (KEEP_WIDTH + 1) (0 : integer) fun (i : integer) (acc : integer) =>
          let sh_amt : integer := kw_int - i
          let mask   : VVal .unsigned KEEP_WIDTH := all_ones >>ᵥ sh_amt
          (inp.monitor_axis_tkeep ==ᵥ mask) ?ᵥ i : acc

      let fl_on_fire : VVal .unsigned LEN_WIDTH :=
        generateIf KEEP_ENABLE
          (VVal.assignTo LEN_WIDTH .unsigned (VVal.addCtx fl_next1 bit_cnt 32))
          (fl_next1 + (1 : VVal .unsigned LEN_WIDTH))

      let (frame_len_next, frame_len_valid_next) :=
        vif beat_fire (fl_on_fire, flv_on_fire) (fl_next1, flv_next0)

      -- ==================== [Seq Process] always @(posedge clk) ====================
      -- frame_len_reg <= frame_len_next; frame_len_valid_reg <= frame_len_valid_next;
      -- if (rst) begin frame_len_reg <= 0; frame_len_valid_reg <= 0; end
      let next_fl  : VVal .unsigned LEN_WIDTH := inp.rst ?ᵥ (0 : VVal .unsigned LEN_WIDTH) : frame_len_next
      let next_flv : VVal .unsigned 1         := inp.rst ?ᵥ (0 : VVal .unsigned 1) : frame_len_valid_next

      ( { frame_len_reg := next_fl, frame_len_valid_reg := next_flv },
        { frame_len := s.frame_len_reg, frame_len_valid := s.frame_len_valid_reg } ) }

/-! ### 3. 形式化功能规格证明（`DATA_WIDTH = 32, KEEP_WIDTH = 4, LEN_WIDTH = 16`，零 `sorry`） -/

abbrev axis_frame_len_32 := axis_frame_len 32 true 4 16

/-- 规格定理 1（帧内温度计 `tkeep` 字节精确计数与 `tlast` 帧尾脉冲规格）：
    在无复位且未处于上一帧报告拍（`rst = 0, frame_len_valid_reg = 0`）的任意有效握手拍（`tvalid = 1, tready = 1`）：
    1. `s'.frame_len_valid_reg` 严格等于 `monitor_axis_tlast`；
    2. 对全部 5 种标准 AXI-Stream 温度计字节掩码（`0000, 0001, 0011, 0111, 1111`），
       累加器精确增加对应有效字节数 `0, 1, 2, 3, 4`！ -/
theorem axis_frame_len_32_beat_count_spec
    (cur_len : VVal .unsigned 16)
    (tlast : VVal .unsigned 1)
    (h_len2  : cur_len.isTwoState = true)
    (h_last2 : tlast.isTwoState = true) :
    let s : FrameLenState 16 := { frame_len_reg := cur_len, frame_len_valid_reg := 0 }
    let mkIn (tk : VVal .unsigned 4) : FrameLenIn 4 :=
      { rst := 0, monitor_axis_tkeep := tk, monitor_axis_tvalid := 1,
        monitor_axis_tready := 1, monitor_axis_tlast := tlast }
    (axis_frame_len_32.step s (mkIn 0b0000)).frame_len_reg = cur_len ∧
    (axis_frame_len_32.step s (mkIn 0b0001)).frame_len_reg = cur_len + 1 ∧
    (axis_frame_len_32.step s (mkIn 0b0011)).frame_len_reg = cur_len + 2 ∧
    (axis_frame_len_32.step s (mkIn 0b0111)).frame_len_reg = cur_len + 3 ∧
    (axis_frame_len_32.step s (mkIn 0b1111)).frame_len_reg = cur_len + 4 ∧
    (axis_frame_len_32.step s (mkIn 0b1111)).frame_len_valid_reg = tlast := by
  revert h_len2 h_last2
  rcases cur_len with ⟨⟨lv, lx⟩⟩
  rcases tlast with ⟨⟨tlv, tlx⟩⟩
  intro h_len2 h_last2
  v05_decide [axis_frame_len_32, axis_frame_len]

/-- 规格定理 2（帧长报告拍后的自动清零与零气泡背靠背新帧无缝启动规格）：
    当处于上一帧长度报告拍（`s.frame_len_valid_reg = 1, rst = 0`）时：
    - 若总线空闲（`tvalid = 0`），下一拍 `frame_len_reg = 0` 且 `frame_len_valid_reg = 0`（单拍脉冲自动结束并清零）；
    - 若背靠背立即到达下一帧首拍（`tvalid = 1, tready = 1, tkeep = 4'b0111, tlast = 0`），
      累加器先清零旧帧长度再计入新帧首拍的 `3` 字节（`s'.frame_len_reg = 3, s'.frame_len_valid_reg = 0`），绝不漏计或串帧！ -/
theorem axis_frame_len_32_post_report_and_b2b_spec
    (old_len : VVal .unsigned 16)
    (tk_idle : VVal .unsigned 4) :
    let s : FrameLenState 16 := { frame_len_reg := old_len, frame_len_valid_reg := 1 }
    let idleIn : FrameLenIn 4 :=
      { rst := 0, monitor_axis_tkeep := tk_idle, monitor_axis_tvalid := 0,
        monitor_axis_tready := 1, monitor_axis_tlast := 0 }
    let b2bIn : FrameLenIn 4 :=
      { rst := 0, monitor_axis_tkeep := 0b0111, monitor_axis_tvalid := 1,
        monitor_axis_tready := 1, monitor_axis_tlast := 0 }
    axis_frame_len_32.step s idleIn = { frame_len_reg := 0, frame_len_valid_reg := 0 } ∧
    axis_frame_len_32.step s b2bIn  = { frame_len_reg := 3, frame_len_valid_reg := 0 } := by
  rcases old_len with ⟨⟨olv, olx⟩⟩
  rcases tk_idle with ⟨⟨tkv, tkx⟩⟩
  v05_decide [axis_frame_len_32, axis_frame_len]

end GoldenCases.AxisFrameLen
