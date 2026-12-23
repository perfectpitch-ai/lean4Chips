/-
  ModuleCases.AxisFrameLen
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 6：
  对照 `cases/verilog/axis_frame_len.v`（并验证与 `GoldenCases.AxisFrameLen` 的无限周期等价性）。

  自顶向下调用链核验：
  - 顶层：`def axis_frame_len ... : Module (FrameLenIn KEEP_WIDTH) (FrameLenOut LEN_WIDTH)`；
  - 完整再现双进程 RTL 结构：
    1. `always_posedge`（带声明初值 `(0, 0)`）驱动状态寄存器信号 `frame_len_reg : reg LEN_WIDTH` 与 `frame_len_valid_reg : reg 1`；
    2. `always_star`（含 `integer` 循环变量与 `vfor`）驱动组合 `reg` 信号 `frame_len_next : reg LEN_WIDTH` 与 `frame_len_valid_next : reg 1`；
    3. `assign` 将寄存器信号驱动到输出线网 `frame_len : wire LEN_WIDTH` 与 `frame_len_valid : wire 1`。
-/
import Verilog05.Prelude
import GoldenCases.AxisFrameLen

open Verilog05

namespace ModuleCases.AxisFrameLen

/-! ### 1. 原名信号级端口定义 -/

structure FrameLenIn (KEEP_WIDTH : parameter := 4) where
  rst                 : wire 1
  monitor_axis_tkeep  : wire KEEP_WIDTH
  monitor_axis_tvalid : wire 1
  monitor_axis_tready : wire 1
  monitor_axis_tlast  : wire 1

structure FrameLenOut (LEN_WIDTH : parameter := 16) where
  frame_len       : wire LEN_WIDTH
  frame_len_valid : wire 1

/-! ### 2. 以 `Module` + `always_star` + `always_posedge` + `assign` 构建的 `axis_frame_len` -/

def axis_frame_len
    (DATA_WIDTH  : parameter := 32)
    (KEEP_ENABLE : parameter Bool := (DATA_WIDTH > 8))
    (KEEP_WIDTH  : parameter := (DATA_WIDTH + 7) / 8)
    (LEN_WIDTH   : parameter := 16) :
    Module (FrameLenIn KEEP_WIDTH) (FrameLenOut LEN_WIDTH) :=
  Module.mk fun inp =>
    -- 单拍组合求值函数（对应 `always @*` 块体，输入当拍寄存器快照 `(fl_cur, flv_cur)`，返回 `(frame_len_next, frame_len_valid_next)`）
    let evalComb (t : Nat) (fl_cur : VVal .unsigned LEN_WIDTH) (flv_cur : VVal .unsigned 1) :
        VVal .unsigned LEN_WIDTH × VVal .unsigned 1 :=
      let fl_next0  : VVal .unsigned LEN_WIDTH := fl_cur
      let flv_next0 : VVal .unsigned 1         := 0
      -- if (frame_len_valid_reg) frame_len_next = 0;
      let fl_next1  : VVal .unsigned LEN_WIDTH :=
        flv_cur ?ᵥ (0 : VVal .unsigned LEN_WIDTH) : fl_next0
      let beat_fire : VVal .unsigned 1 := (inp.monitor_axis_tready t) &&ᵥ (inp.monitor_axis_tvalid t)
      let flv_on_fire : VVal .unsigned 1 :=
        (inp.monitor_axis_tlast t) ?ᵥ (1 : VVal .unsigned 1) : flv_next0
      -- 温度计 `tkeep` 有界 `for` 循环字节计数（索引 `i : integer`）
      let kw_int   : integer := VVal.ofInt 32 .signed (Int.ofNat KEEP_WIDTH)
      let all_ones : VVal .unsigned KEEP_WIDTH := VVal.allOnes KEEP_WIDTH .unsigned
      let bit_cnt  : integer :=
        vfor (KEEP_WIDTH + 1) (0 : integer) fun (i : integer) (acc : integer) =>
          let mask : VVal .unsigned KEEP_WIDTH := all_ones >>ᵥ (kw_int - i)
          ((inp.monitor_axis_tkeep t) ==ᵥ mask) ?ᵥ i : acc
      let fl_on_fire : VVal .unsigned LEN_WIDTH :=
        generateIf KEEP_ENABLE
          (VVal.assignTo LEN_WIDTH .unsigned (VVal.addCtx fl_next1 bit_cnt 32))
          (fl_next1 + (1 : VVal .unsigned LEN_WIDTH))
      vif beat_fire (fl_on_fire, flv_on_fire) (fl_next1, flv_next0)

    -- [Seq Process] 对照 `always @(posedge clk)`（带声明初值 `frame_len_reg = 0, frame_len_valid_reg = 1'b0`）
    let seq_regs : Signal (VVal .unsigned LEN_WIDTH × VVal .unsigned 1) :=
      always_posedge
        (fun t (fl_prev, flv_prev) =>
          let (fl_nxt, flv_nxt) := evalComb t fl_prev flv_prev
          ( (inp.rst t) ?ᵥ (0 : VVal .unsigned LEN_WIDTH) : fl_nxt,
            (inp.rst t) ?ᵥ (0 : VVal .unsigned 1)         : flv_nxt ))
        (0, 0)

    let frame_len_reg       : reg LEN_WIDTH := fun t => (seq_regs t).1
    let frame_len_valid_reg : reg 1         := fun t => (seq_regs t).2

    -- [Comb Process] 对照 `always @*` 产出的组合过程 `reg` 信号（保留原名与第 3 层 `always_star` 显式调用）
    let comb_pair := always_star (fun t => evalComb t (frame_len_reg t) (frame_len_valid_reg t))
    let _frame_len_next       : reg LEN_WIDTH := fun t => (comb_pair t).1
    let _frame_len_valid_next : reg 1         := fun t => (comb_pair t).2

    -- [Comb Outputs] 对照 `assign frame_len = frame_len_reg; assign frame_len_valid = frame_len_valid_reg;`
    let frame_len       : wire LEN_WIDTH := assign frame_len_reg
    let frame_len_valid : wire 1         := assign frame_len_valid_reg
    { frame_len, frame_len_valid }

abbrev axis_frame_len_32 := axis_frame_len 32 true 4 16

/-! ### 3. 基于 `Module` 端口信号流的跨周期形式化证明与 Golden 等价证明（零 `sorry`） -/

/-- 定理 1（跨 4 拍完整帧统计与自动清零黑盒时序规格）：
    对任意起始周期 `t`：
    - 第 `t` 拍：`rst = 1` 清零测量器；
    - 第 `t + 1` 拍：首拍有效传输 `tkeep = 4'b1111`（4 字节，`tlast = 0`）；
    - 第 `t + 2` 拍：尾拍有效传输 `tkeep = 4'b0111`（3 字节，`tlast = 1`）；
    - 第 `t + 3` 拍：总线空闲（`tvalid = 0`）；
    则输出线网在第 `t + 3` 拍精确报告帧总长 `frame_len = 7` 且拉高单拍脉冲 `frame_len_valid = 1`，
    并在第 `t + 4` 拍自动归零 `frame_len = 0, frame_len_valid = 0`！ -/
theorem axis_frame_len_mod_two_beat_frame_temporal_spec (inp : FrameLenIn 4) (t : Nat)
    (h_r0 : inp.rst t = 1)
    (h_r1 : inp.rst (t + 1) = 0) (h_v1 : inp.monitor_axis_tvalid (t + 1) = 1)
    (h_y1 : inp.monitor_axis_tready (t + 1) = 1) (h_k1 : inp.monitor_axis_tkeep (t + 1) = 0b1111)
    (h_l1 : inp.monitor_axis_tlast (t + 1) = 0)
    (h_r2 : inp.rst (t + 2) = 0) (h_v2 : inp.monitor_axis_tvalid (t + 2) = 1)
    (h_y2 : inp.monitor_axis_tready (t + 2) = 1) (h_k2 : inp.monitor_axis_tkeep (t + 2) = 0b0111)
    (h_l2 : inp.monitor_axis_tlast (t + 2) = 1)
    (h_r3 : inp.rst (t + 3) = 0) (h_v3 : inp.monitor_axis_tvalid (t + 3) = 0) :
    let u := Module.instantiate "u_flen" axis_frame_len_32 inp
    u.frame_len       (t + 3) = 7 ∧
    u.frame_len_valid (t + 3) = 1 ∧
    u.frame_len       (t + 4) = 0 ∧
    u.frame_len_valid (t + 4) = 0 := by
  dsimp only
  simp only [Module.instantiate, axis_frame_len_32, axis_frame_len, assign, always_posedge_succ,
             h_r0, h_r1, h_v1, h_y1, h_k1, h_l1, h_r2, h_v2, h_y2, h_k2, h_l2, h_r3, h_v3]
  generalize (always_posedge _ (0, 0) t : VVal .unsigned 16 × VVal .unsigned 1) = st_t
  generalize inp.monitor_axis_tready t       = rdy0
  generalize inp.monitor_axis_tvalid t       = val0
  generalize inp.monitor_axis_tlast  t       = lst0
  generalize inp.monitor_axis_tkeep  t       = kp0
  generalize inp.monitor_axis_tready (t + 3) = rdy3
  generalize inp.monitor_axis_tlast  (t + 3) = lst3
  generalize inp.monitor_axis_tkeep  (t + 3) = kp3
  rcases st_t with ⟨⟨⟨flv, flx⟩⟩, ⟨⟨fvv, fvx⟩⟩⟩
  rcases rdy3 with ⟨⟨r3v, r3x⟩⟩
  v05_decide

/-- 定理 2（与 `GoldenCases.AxisFrameLen` 在任意参数配置与无限周期 `∀ t : Nat` 上的全轨迹严格等价）： -/
theorem axis_frame_len_equiv_golden
    (DATA_WIDTH : parameter) (KEEP_ENABLE : parameter Bool)
    (KEEP_WIDTH : parameter) (LEN_WIDTH : parameter)
    (s_in : Signal (GoldenCases.AxisFrameLen.FrameLenIn KEEP_WIDTH)) :
    let inp : FrameLenIn KEEP_WIDTH :=
      { rst                 := fun t => (s_in t).rst
        monitor_axis_tkeep  := fun t => (s_in t).monitor_axis_tkeep
        monitor_axis_tvalid := fun t => (s_in t).monitor_axis_tvalid
        monitor_axis_tready := fun t => (s_in t).monitor_axis_tready
        monitor_axis_tlast  := fun t => (s_in t).monitor_axis_tlast }
    let u := (axis_frame_len DATA_WIDTH KEEP_ENABLE KEEP_WIDTH LEN_WIDTH).inst inp
    let g := (GoldenCases.AxisFrameLen.axis_frame_len DATA_WIDTH KEEP_ENABLE KEEP_WIDTH LEN_WIDTH).run s_in
    ∀ t : Nat,
      u.frame_len t       = (g t).frame_len ∧
      u.frame_len_valid t = (g t).frame_len_valid := by
  intro inp u g
  let evalComb (t : Nat) (fl_cur : VVal .unsigned LEN_WIDTH) (flv_cur : VVal .unsigned 1) :=
    let fl_next1 := flv_cur ?ᵥ (0 : VVal .unsigned LEN_WIDTH) : fl_cur
    let beat_fire := (inp.monitor_axis_tready t) &&ᵥ (inp.monitor_axis_tvalid t)
    let flv_on_fire := (inp.monitor_axis_tlast t) ?ᵥ (1 : VVal .unsigned 1) : (0 : VVal .unsigned 1)
    let kw_int : integer := VVal.ofInt 32 .signed (Int.ofNat KEEP_WIDTH)
    let all_ones : VVal .unsigned KEEP_WIDTH := VVal.allOnes KEEP_WIDTH .unsigned
    let bit_cnt : integer :=
      vfor (KEEP_WIDTH + 1) (0 : integer) fun (i : integer) (acc : integer) =>
        ((inp.monitor_axis_tkeep t) ==ᵥ (all_ones >>ᵥ (kw_int - i))) ?ᵥ i : acc
    let fl_on_fire :=
      generateIf KEEP_ENABLE
        (VVal.assignTo LEN_WIDTH .unsigned (VVal.addCtx fl_next1 bit_cnt 32))
        (fl_next1 + (1 : VVal .unsigned LEN_WIDTH))
    vif beat_fire (fl_on_fire, flv_on_fire) (fl_next1, (0 : VVal .unsigned 1))
  let seqStep (t : Nat) (p : VVal .unsigned LEN_WIDTH × VVal .unsigned 1) :=
    let (fl_nxt, flv_nxt) := evalComb t p.1 p.2
    ( (inp.rst t) ?ᵥ (0 : VVal .unsigned LEN_WIDTH) : fl_nxt,
      (inp.rst t) ?ᵥ (0 : VVal .unsigned 1)         : flv_nxt )
  have h_st : ∀ t : Nat,
      let gst := (GoldenCases.AxisFrameLen.axis_frame_len DATA_WIDTH KEEP_ENABLE KEEP_WIDTH LEN_WIDTH).stateStream s_in t
      always_posedge seqStep (0, 0) t = (gst.frame_len_reg, gst.frame_len_valid_reg) := by
    intro t
    induction t with
    | zero => rfl
    | succ k ih =>
      simp only [always_posedge_succ, VModule.stateStream_succ]
      rw [ih]
      rfl
  intro t
  have h_t := h_st t
  dsimp only [u, g, axis_frame_len, GoldenCases.AxisFrameLen.axis_frame_len, VModule.run, VModule.out, assign]
  change (VVal.assignTo LEN_WIDTH .unsigned (always_posedge seqStep (0, 0) t).1 = _) ∧
         (VVal.assignTo 1 .unsigned (always_posedge seqStep (0, 0) t).2 = _)
  rw [h_t]
  simp only [VVal.assignTo, FourVec.zeroExtend, BitVec.setWidth_eq]
  exact ⟨rfl, rfl⟩

end ModuleCases.AxisFrameLen
