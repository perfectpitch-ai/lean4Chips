/-
  ModuleCases.ServAligner
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 2：
  对照 `cases/verilog/serv_aligner.v`（并验证与 `GoldenCases.ServAligner` 的无限周期等价性）。

  自顶向下调用链核验：
  - 顶层：`def serv_aligner : Module AlignerIn AlignerOut`；
  - 端口层：`AlignerIn` 与 `AlignerOut` 全部采用第 2 层原名 `wire 1` / `wire 32`；
  - 内部信号与逻辑层：
    • 两个独立的第 3 层 `always_posedge` 过程块分别驱动未复位 `lower_hw : reg 16` 与同步复位 `ctrl_misal : reg 1`
      （与原 Verilog 中两个独立的 `always @(posedge clk)` 块 1:1 对应！）；
    • 全部 6 条连续赋值均显式调用第 3 层 `assign` 驱动 `ibus_rdt_concat : wire 32`、`ack_en : wire 1` 及输出 `wire`。
-/
import Verilog05.Prelude
import GoldenCases.ServAligner

open Verilog05

namespace ModuleCases.ServAligner

/-! ### 1. 原名信号级端口束定义 -/

structure AlignerIn where
  rst           : wire 1   -- input wire rst
  i_ibus_adr    : wire 32  -- input wire [31:0] i_ibus_adr
  i_ibus_cyc    : wire 1   -- input wire i_ibus_cyc
  i_wb_ibus_rdt : wire 32  -- input wire [31:0] i_wb_ibus_rdt
  i_wb_ibus_ack : wire 1   -- input wire i_wb_ibus_ack

structure AlignerOut where
  o_ibus_rdt    : wire 32  -- output wire [31:0] o_ibus_rdt
  o_ibus_ack    : wire 1   -- output wire o_ibus_ack
  o_wb_ibus_adr : wire 32  -- output wire [31:0] o_wb_ibus_adr
  o_wb_ibus_cyc : wire 1   -- output wire o_wb_ibus_cyc

/-! ### 2. 以 `Module` 顶层实例化的 `serv_aligner` RTL 实现 -/

def serv_aligner : Module AlignerIn AlignerOut :=
  Module.mk fun inp =>
    -- [Seq 1] 对照:
    -- reg [15:0] lower_hw;
    -- always @(posedge clk) if (i_wb_ibus_ack) lower_hw <= i_wb_ibus_rdt[31:16];
    let lower_hw : reg 16 :=
      always_posedge fun t prev =>
        (inp.i_wb_ibus_ack t) ?ᵥ (inp.i_wb_ibus_rdt t)⟦31 : 16⟧ : prev

    -- [Seq 2] 对照:
    -- reg ctrl_misal;
    -- always @(posedge clk)
    --   if (rst) ctrl_misal <= 0;
    --   else if (i_wb_ibus_ack & i_ibus_adr[1]) ctrl_misal <= !ctrl_misal;
    let ctrl_misal : reg 1 :=
      always_posedge fun t prev =>
        let toggle_en : VVal .unsigned 1 := (inp.i_wb_ibus_ack t) &&& (inp.i_ibus_adr t)⟦1⟧
        (inp.rst t) ?ᵥ (0 : VVal .unsigned 1) :
          (toggle_en ?ᵥ (!ᵥ prev) : prev)

    -- [Comb] 对照: wire [31:0] ibus_rdt_concat; assign ibus_rdt_concat = {i_wb_ibus_rdt[15:0], lower_hw};
    let ibus_rdt_concat : wire 32 :=
      assign (fun t => (inp.i_wb_ibus_rdt t)⟦15 : 0⟧ ++ (lower_hw t))

    -- [Comb] 对照: wire ack_en; assign ack_en = !(i_ibus_adr[1] & !ctrl_misal);
    let ack_en : wire 1 :=
      assign (fun t => !ᵥ ((inp.i_ibus_adr t)⟦1⟧ &&& (!ᵥ (ctrl_misal t))))

    -- [Comb Outputs] 对照 4 条输出 `assign` 语句
    let o_wb_ibus_adr : wire 32 :=
      assign (fun t => (ctrl_misal t) ?ᵥ ((inp.i_ibus_adr t) + (4 : VVal .unsigned 32)) : (inp.i_ibus_adr t))
    let o_wb_ibus_cyc : wire 1 :=
      assign inp.i_ibus_cyc
    let o_ibus_ack : wire 1 :=
      assign (inp.i_wb_ibus_ack &&& ack_en)
    let o_ibus_rdt : wire 32 :=
      assign (fun t => (ctrl_misal t) ?ᵥ (ibus_rdt_concat t) : (inp.i_wb_ibus_rdt t))

    { o_ibus_rdt, o_ibus_ack, o_wb_ibus_adr, o_wb_ibus_cyc }

/-! ### 3. 基于 `Module` 端口信号流的黑盒跨周期形式化验证与 Golden 等价证明（零 `sorry`） -/

/-- 定理 1（纯信号级黑盒时序属性 — 32 位对齐取指单拍直通）：
    在任意周期 `t`，若第 `t` 拍施加同步复位 `inp.rst t = 1` 使对齐器就绪，
    且第 `t + 1` 拍请求字对齐地址（`(inp.i_ibus_adr (t + 1))⟦1⟧ = 0`），
    则第 `t + 1` 拍模块输出线网满足零延迟直通：`wb_adr = ibus_adr`、`ibus_ack = wb_ack`、`ibus_rdt = wb_rdt`！ -/
theorem serv_aligner_mod_aligned_temporal_spec (inp : AlignerIn) (t : Nat)
    (h_rst  : inp.rst t = 1)
    (h_ack2 : (inp.i_wb_ibus_ack (t + 1)).isTwoState = true)
    (h_alig : (inp.i_ibus_adr (t + 1))⟦1⟧ = 0) :
    let u := Module.instantiate "u_aligner" serv_aligner inp
    u.o_wb_ibus_adr (t + 1) = inp.i_ibus_adr (t + 1) ∧
    u.o_ibus_ack    (t + 1) = inp.i_wb_ibus_ack (t + 1) ∧
    u.o_ibus_rdt    (t + 1) = inp.i_wb_ibus_rdt (t + 1) := by
  -- 展开 `Module` 与 `assign`、`always_posedge_succ`，将第 `t` 拍的任意旧寄存器值抽象为符号四态变量后由 `v05_decide` 一键闭合
  dsimp only
  simp only [Module.instantiate, serv_aligner, assign, Signal.band_apply, always_posedge_succ, h_rst]
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1)  = cm_t
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 16) = lh_t
  revert h_alig h_ack2
  generalize inp.i_ibus_adr    (t + 1) = adr1
  generalize inp.i_wb_ibus_rdt (t + 1) = rdt1
  generalize inp.i_wb_ibus_ack (t + 1) = ack1
  rcases cm_t with ⟨⟨cmv, cmx⟩⟩
  rcases lh_t with ⟨⟨lhv, lhx⟩⟩
  rcases adr1 with ⟨⟨av, ax⟩⟩
  rcases rdt1 with ⟨⟨rv, rx⟩⟩
  rcases ack1 with ⟨⟨kv, kx⟩⟩
  intro h_alig h_ack2
  v05_decide

/-- 定理 2（纯信号级黑盒三拍时序事务证明 — 16 位半字非对齐跨字拼接）：
    对**任意起始周期 `t : Nat`**（即便未复位寄存器 `lower_hw t` 处于全 `'bx` 状态！）：
    - 第 `t` 拍：`inp.rst t = 1` 同步复位状态机；
    - 第 `t + 1` 拍：`rst = 0`，请求非对齐地址 `pc`（`pc[1] = 1`），Wishbone 返回低字 `w_lo` 且 `wb_ack = 1`；
    - 第 `t + 2` 拍：`rst = 0`，保持同一 `pc`，Wishbone 返回高字 `w_hi` 且 `wb_ack = 1`；
    则例化模块的输出 `wire` 在第 `t + 1` 拍访问 `pc` 并抑制 `o_ibus_ack = 0`，
    在第 `t + 2` 拍自动访问 `pc + 4`、拉高 `o_ibus_ack = 1` 并输出跨边界重组指令 `{w_hi[15:0], w_lo[31:16]}`！ -/
theorem serv_aligner_mod_misaligned_temporal_spec
    (inp : AlignerIn) (t : Nat)
    (pc w_lo w_hi : VVal .unsigned 32)
    (h_mis  : pc⟦1⟧ = 1)
    (h_rst0 : inp.rst t = 1)
    (h_rst1 : inp.rst (t + 1) = 0)
    (h_adr1 : inp.i_ibus_adr (t + 1) = pc)
    (h_rdt1 : inp.i_wb_ibus_rdt (t + 1) = w_lo)
    (h_ack1 : inp.i_wb_ibus_ack (t + 1) = 1)
    (h_adr2 : inp.i_ibus_adr (t + 2) = pc)
    (h_rdt2 : inp.i_wb_ibus_rdt (t + 2) = w_hi)
    (h_ack2 : inp.i_wb_ibus_ack (t + 2) = 1) :
    let u := Module.instantiate "u_aligner" serv_aligner inp
    u.o_wb_ibus_adr (t + 1) = pc ∧
    u.o_ibus_ack    (t + 1) = 0 ∧
    u.o_wb_ibus_adr (t + 2) = (pc + (4 : VVal .unsigned 32)) ∧
    u.o_ibus_ack    (t + 2) = 1 ∧
    u.o_ibus_rdt    (t + 2) = (w_hi⟦15 : 0⟧ ++ w_lo⟦31 : 16⟧) := by
  dsimp only
  simp only [Module.instantiate, serv_aligner, assign, Signal.band_apply, always_posedge_succ,
             h_rst0, h_rst1, h_adr1, h_rdt1, h_ack1, h_adr2, h_rdt2, h_ack2]
  -- 将第 `t` 拍的两个寄存器状态概括为任意四态初值（包含上电 `'bx`），无需对 `t` 归纳即证任意时刻成立！
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 1)  = cm_t
  generalize (always_posedge _ HasInitX.initX t : VVal .unsigned 16) = lh_t
  generalize inp.i_wb_ibus_ack t = ack0
  generalize inp.i_wb_ibus_rdt t = rdt0
  revert h_mis
  rcases pc   with ⟨⟨pcv, pcx⟩⟩
  rcases w_lo with ⟨⟨wlv, wlx⟩⟩
  rcases w_hi with ⟨⟨whv, whx⟩⟩
  rcases cm_t with ⟨⟨cmv, cmx⟩⟩
  rcases lh_t with ⟨⟨lhv, lhx⟩⟩
  rcases ack0 with ⟨⟨a0v, a0x⟩⟩
  rcases rdt0 with ⟨⟨r0v, r0x⟩⟩
  intro h_mis
  v05_decide

/-- 定理 3（与 `GoldenCases.ServAligner` 在无限时钟周期 `∀ t : Nat` 上的全轨迹严格等价证明）：
    证明本 `Module`（由两个独立 `always_posedge` 寄存器与 6 条 `assign` 线网组装）
    在任意无限输入流上与单拍状态机参照模型 `GoldenCases.ServAligner.serv_aligner` 逐拍输出完全一致！ -/
theorem serv_aligner_equiv_golden
    (s_in : Signal GoldenCases.ServAligner.AlignerIn) :
    let inp : AlignerIn :=
      { rst           := fun t => (s_in t).rst
        i_ibus_adr    := fun t => (s_in t).i_ibus_adr
        i_ibus_cyc    := fun t => (s_in t).i_ibus_cyc
        i_wb_ibus_rdt := fun t => (s_in t).i_wb_ibus_rdt
        i_wb_ibus_ack := fun t => (s_in t).i_wb_ibus_ack }
    let u := serv_aligner.inst inp
    let g := GoldenCases.ServAligner.serv_aligner.run s_in
    ∀ t : Nat,
      u.o_ibus_rdt t    = (g t).o_ibus_rdt ∧
      u.o_ibus_ack t    = (g t).o_ibus_ack ∧
      u.o_wb_ibus_adr t = (g t).o_wb_ibus_adr ∧
      u.o_wb_ibus_cyc t = (g t).o_wb_ibus_cyc := by
  intro inp u g
  -- 先通过简单归纳证明两个独立 `always_posedge` 寄存器在每一拍恰好等于 `GoldenCases` 状态流的两个字段
  have h_state : ∀ t : Nat,
      let st := GoldenCases.ServAligner.serv_aligner.stateStream s_in t
      (always_posedge (fun k prev => (inp.i_wb_ibus_ack k) ?ᵥ (inp.i_wb_ibus_rdt k)⟦31 : 16⟧ : prev) HasInitX.initX t = st.lower_hw) ∧
      (always_posedge (fun k prev =>
        let toggle_en := (inp.i_wb_ibus_ack k) &&& (inp.i_ibus_adr k)⟦1⟧
        (inp.rst k) ?ᵥ (0 : VVal .unsigned 1) : (toggle_en ?ᵥ (!ᵥ prev) : prev)) HasInitX.initX t = st.ctrl_misal) := by
    intro t
    induction t with
    | zero => exact ⟨rfl, rfl⟩
    | succ k ih =>
      simp only [always_posedge_succ, VModule.stateStream_succ,
                 GoldenCases.ServAligner.serv_aligner, VModule.mkSeq, VModule.step]
      rw [ih.1, ih.2]
      exact ⟨rfl, rfl⟩
  -- 状态对齐后，全部 4 路 `assign` 组合输出在任意周期 `t` 均由定义直接相等 (`rfl`)！
  intro t
  have ⟨hlh, hcm⟩ := h_state t
  dsimp only [u, g, serv_aligner, GoldenCases.ServAligner.serv_aligner,
              VModule.run, VModule.mkSeq, VModule.out, assign, Signal.band_apply]
  rw [hlh, hcm]
  exact ⟨rfl, rfl, rfl, rfl⟩

end ModuleCases.ServAligner
