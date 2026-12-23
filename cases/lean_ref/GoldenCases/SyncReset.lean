/-
  GoldenCases.SyncReset
  第 0 阶段黄金测例 1：对照开源模块 `cases/verilog/sync_reset.v`（Alex Forencich `verilog-axis`，MIT）。
  核心语义覆盖：
  - 参数化深度 `parameter N = 2`（支持任意 `N ≥ 2`）；
  - 声明期初值 `reg [N-1:0] sync_reg = {N{1'b1}};`；
  - 异步置位、同步移位释放复位同步器 `always @(posedge clk or posedge rst)`；
  - 形式化验证定理：
    1. 异步立即置位安全性：任意时刻 `t` 只要 `rst t = 1`，当拍输出 `out t` 立即为确定 `1`（零时钟延迟）；
    2. `N` 拍精确同步释放定理（`N = 2` 与 `N = 4`）：复位撤销后保持 `N - 1` 拍高电平，并在第 `N` 个时钟沿精确拉低为 `0`。
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.SyncReset

/-! ### 1. RTL 高可读对译模型（严格保留 `parameter`、`wire`、`reg`、`assign`、`always_posedge_rst` 结构） -/

/-- 对照 `module sync_reset #(parameter N = 2) (input wire clk, input wire rst, output wire out)`：
    直接以信号映射 `wire 1 → wire 1` 表达。 -/
def sync_reset (N : parameter := 2) (rst : wire 1) : wire 1 :=
  -- 对照: reg [N-1:0] sync_reg = {N{1'b1}};
  let reset_ones : VVal .unsigned N := VVal.allOnes N .unsigned
  -- 对照:
  -- always @(posedge clk or posedge rst) begin
  --     if (rst) sync_reg <= {N{1'b1}};
  --     else     sync_reg <= {sync_reg[N-2:0], 1'b0};
  -- end
  let sync_reg : reg N :=
    always_posedge_rst rst reset_ones
      (fun _ prev =>
        VVal.assignTo N .unsigned (prev⟦N - 2 : 0⟧ ++ (0 : VVal .unsigned 1)))
      reset_ones
  -- 对照: assign out = sync_reg[N-1];
  assign (fun t => (sync_reg t)⟦N - 1⟧) 1 .unsigned

/-! ### 2. 可执行波形采样（`N = 2`） -/

def tb_rst : wire 1 := Signal.ofList 0 [1, 0, 0, 0, 1, 0, 0]
def tb_out : wire 1 := sync_reset 2 tb_rst

#eval IO.println <| Signal.renderWaveTable 7
  [ ("rst", fun t => toString (tb_rst t)),
    ("out", fun t => toString (tb_out t)) ]

/-! ### 3. 形式化功能规格证明（零 `sorry`） -/

/-- 规格定理 1（异步置位即时性）：对于标准 `N = 2` 复位同步器，在任意周期 `t`（含第 `0` 拍与任意运行拍），
    只要输入 `rst t = 1`，输出 `out t` 在同一拍立即为确定 `1'b1`。 -/
theorem sync_reset_2_async_assert (rst : wire 1) (t : Nat)
    (h_rst : rst t = 1) :
    sync_reset 2 rst t = 1 := by
  cases t with
  | zero =>
    simp only [sync_reset, assign, always_posedge_rst_zero, h_rst]
    v05_decide
  | succ k =>
    simp only [sync_reset, assign, always_posedge_rst_succ, h_rst]
    v05_decide

/-- 规格定理 2（`N = 2` 两级同步精确释放延迟）：
    若第 `t` 拍 `rst t = 1` 处于复位有效态，并在第 `t + 1` 拍起撤销复位（连续保持 `rst = 0`），
    由于第 `t → t + 1` 时钟沿采样到 `rst t = 1` 保持全 `1`，随后经历 `N = 2` 个有效时钟沿（`t+1 → t+2` 与 `t+2 → t+3`）依次移入 `0`，
    输出 `out` 在第 `t + 1`、`t + 2` 拍保持高电平 `1'b1`（保证至少 2 个完整恢复周期），并在第 `t + 3` 拍精确拉低为 `1'b0`！ -/
theorem sync_reset_2_release_spec (rst : wire 1) (t : Nat)
    (h_t0 : rst t = 1)
    (h_t1 : rst (t + 1) = 0)
    (h_t2 : rst (t + 2) = 0)
    (h_t3 : rst (t + 3) = 0) :
    sync_reset 2 rst (t + 1) = 1 ∧
    sync_reset 2 rst (t + 2) = 1 ∧
    sync_reset 2 rst (t + 3) = 0 := by
  cases t with
  | zero =>
    simp only [sync_reset, assign, always_posedge_rst_succ, always_posedge_rst_zero, h_t0, h_t1, h_t2, h_t3]
    v05_decide
  | succ k =>
    simp only [sync_reset, assign, always_posedge_rst_succ, h_t0, h_t1, h_t2, h_t3]
    v05_decide

/-- 规格定理 3（参数化扩展验证 `N = 4` 四级同步精确释放延迟）：
    若第 `0` 拍 `rst 0 = 1`，第 `1..5` 拍保持 `rst = 0`，
    则第 `1..4` 拍（整 4 个恢复周期）输出均维持确定 `1'b1`，到第 `5` 拍（经历 4 个 `rst = 0` 上升沿后）精确释放为 `1'b0`！ -/
theorem sync_reset_4_release_spec (rst : wire 1)
    (h0 : rst 0 = 1) (h1 : rst 1 = 0) (h2 : rst 2 = 0)
    (h3 : rst 3 = 0) (h4 : rst 4 = 0) (h5 : rst 5 = 0) :
    sync_reset 4 rst 1 = 1 ∧
    sync_reset 4 rst 2 = 1 ∧
    sync_reset 4 rst 3 = 1 ∧
    sync_reset 4 rst 4 = 1 ∧
    sync_reset 4 rst 5 = 0 := by
  simp only [sync_reset, assign, always_posedge_rst_succ, always_posedge_rst_zero, h0, h1, h2, h3, h4, h5]
  v05_decide

end GoldenCases.SyncReset
