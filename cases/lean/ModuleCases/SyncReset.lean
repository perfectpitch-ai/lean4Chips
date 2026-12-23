/-
  ModuleCases.SyncReset
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 1：
  对照 `cases/verilog/sync_reset.v`（并可与参照模型 `GoldenCases.SyncReset` 对比）。

  自顶向下调用链核验：
  - 顶层由 `Module (SyncResetIn) (SyncResetOut)` 实例化；
  - 端口结构体字段严格使用第 2 层原名信号类型 `wire 1`；
  - 模块内部使用第 2 层 `reg N`、第 3 层异步复位时序原语 `always_posedge_rst` 与连续赋值 `assign`；
  - 底层表达式使用第 1 层 `parameter`、`VVal` 及切片语法 `x⟦hi : lo⟧`、`x⟦k⟧`。
-/
import Verilog05.Prelude
import GoldenCases.SyncReset

open Verilog05

namespace ModuleCases.SyncReset

/-! ### 1. 原名信号级端口定义（`input wire` / `output wire`） -/

structure SyncResetIn where
  rst : wire 1  -- 对照: input wire rst

structure SyncResetOut where
  out : wire 1  -- 对照: output wire out

/-! ### 2. 以 `Module` 顶层实例化的 `sync_reset` RTL 实现 -/

/-- 对照 `module sync_reset #(parameter N = 2) (input wire clk, input wire rst, output wire out)`。 -/
def sync_reset (N : parameter := 2) : Module SyncResetIn SyncResetOut :=
  Module.mk fun inp =>
    -- 对照: reg [N-1:0] sync_reg = {N{1'b1}};
    let init_ones : VVal .unsigned N := VVal.allOnes N .unsigned

    -- 对照:
    -- always @(posedge clk or posedge rst) begin
    --     if (rst) sync_reg <= {N{1'b1}};
    --     else     sync_reg <= {sync_reg[N-2:0], 1'b0};
    -- end
    let sync_reg : reg N :=
      always_posedge_rst inp.rst init_ones
        (fun _ prev =>
          VVal.assignTo N .unsigned (prev⟦N - 2 : 0⟧ ++ (0 : VVal .unsigned 1)))
        init_ones

    -- 对照: assign out = sync_reg[N-1];
    let out : wire 1 := assign (fun t => (sync_reg t)⟦N - 1⟧) 1 .unsigned

    { out := out }

/-! ### 3. 基于 `Module` 实例的形式化功能规格证明与 Golden 等价证明（零 `sorry`） -/

/-- 定理 1（任意周期异步立即置位）：通过 `Module.instantiate` 例化 `sync_reset 2` 后，
    在任意周期 `t`，只要输入线网 `inp.rst t = 1`，输出线网 `u.out t` 当拍立即为 `1`。 -/
theorem sync_reset_mod_async_assert (inp : SyncResetIn) (t : Nat)
    (h_rst : inp.rst t = 1) :
    let u := Module.instantiate "u_sync_rst" (sync_reset 2) inp
    u.out t = 1 := by
  -- 展开顶层 `Module.instantiate` → 第 3 层 `assign` / `always_posedge_rst` → 第 1 层 `VVal`
  cases t with
  | zero =>
    simp only [Module.instantiate, sync_reset, assign, always_posedge_rst_zero, h_rst]
    v05_decide
  | succ k =>
    simp only [Module.instantiate, sync_reset, assign, always_posedge_rst_succ, h_rst]
    v05_decide

/-- 定理 2（`N = 2` 精确两级同步释放黑盒时序规格）：
    在任意起始周期 `t` 处于复位 `inp.rst t = 1`，随后 `t+1 .. t+3` 撤销复位（`rst = 0`），
    例化模块的输出线网在 `t+1, t+2` 保持 `1`，并在 `t+3` 精确释放为 `0`。 -/
theorem sync_reset_mod_release_spec (inp : SyncResetIn) (t : Nat)
    (h0 : inp.rst t = 1)
    (h1 : inp.rst (t + 1) = 0)
    (h2 : inp.rst (t + 2) = 0)
    (h3 : inp.rst (t + 3) = 0) :
    let u := Module.instantiate "u_sync_rst" (sync_reset 2) inp
    u.out (t + 1) = 1 ∧
    u.out (t + 2) = 1 ∧
    u.out (t + 3) = 0 := by
  cases t with
  | zero =>
    simp only [Module.instantiate, sync_reset, assign,
               always_posedge_rst_succ, always_posedge_rst_zero, h0, h1, h2, h3]
    v05_decide
  | succ k =>
    simp only [Module.instantiate, sync_reset, assign,
               always_posedge_rst_succ, h0, h1, h2, h3]
    v05_decide

/-- 定理 3（与 `GoldenCases.SyncReset` 在任意参数 `N` 与无限时钟周期上的全轨迹严格等价）： -/
theorem sync_reset_equiv_golden (N : parameter) (rst_sig : wire 1) (t : Nat) :
    ((sync_reset N).inst { rst := rst_sig }).out t =
    GoldenCases.SyncReset.sync_reset N rst_sig t := rfl

end ModuleCases.SyncReset
