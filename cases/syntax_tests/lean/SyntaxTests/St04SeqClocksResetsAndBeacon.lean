/-
  SyntaxTests.St04SeqClocksResetsAndBeacon
  极端语法测试模块 04：对照 `cases/syntax_tests/verilog/st04_seq_clocks_resets_and_beacon.v`
  覆盖要点：
  - [S1] 零外部数据载荷输入（纯控制输入 + 自激状态机输出，同时覆盖 `output wire` 与 `output reg`）
  - [S2..S3] 声明初值寄存器 `reg [3:0] beacon_lfsr = 4'b1001` 与完全不接任何端口的孤立自增状态机 `orphan_ghost_q`
  - [S4] `always_posedge` 驱动的最大周期（15）自激斐波那契 LFSR（带同步复位与 `hold` 保持）
  - [S5] `always_posedge_rst` 异步高有效复位计数器
  - [S6] `always_posedge_rstn` 异步低有效复位 + 左值拼接非阻塞赋值 `{out_arstn_wrap, out_arstn_acc} <= ...`
  - [S7] `always_negedge` 下降沿触发快照寄存器
-/
import Verilog05.Prelude

open Verilog05

namespace SyntaxTests.St04SeqClocksResetsAndBeacon

-- [S1] 零数据输入控制端口束与混合 `wire` / `reg` 输出端口束
structure St04In where
  arst     : wire 1
  arst_n   : wire 1
  sync_rst : wire 1
  hold     : wire 1

structure St04Out where
  out_beacon_lfsr  : wire 4
  out_arst_cnt     : reg 4
  out_arstn_acc    : reg 4
  out_arstn_wrap   : reg 1
  out_negedge_snap : reg 4

@[simp] def lfsrNext (inp : St04In) (t : Nat) (q : VVal .unsigned 4) : VVal .unsigned 4 :=
  vif (inp.sync_rst t) (0b1001 : VVal .unsigned 4)
    (vif (!ᵥ (inp.hold t)) ((q⟦2 : 0⟧) ++ ((q⟦3⟧) ^^^ (q⟦2⟧))) q)

def st04_seq_clocks_resets_and_beacon : Module St04In St04Out :=
  Module.mk fun inp =>
    -- [S2 & S3] 完全孤立的内部时序进程 `orphan_ghost_q <= orphan_ghost_q + 8'd5`（与所有端口无关）
    let _orphan_ghost_q : reg 8 :=
      always_posedge (fun _ prev => prev + (5 : VVal .unsigned 8)) (0x3C : VVal .unsigned 8)

    -- [S4] 带声明初值 `4'b1001` 的自激 4-bit LFSR 与输出连续赋值
    let beacon_lfsr : reg 4 :=
      always_posedge (lfsrNext inp) (0b1001 : VVal .unsigned 4)
    let out_beacon_lfsr : wire 4 := assign beacon_lfsr

    -- [S5] 异步高有效复位计数器 `always @(posedge clk or posedge arst)`
    let out_arst_cnt : reg 4 :=
      always_posedge_rst inp.arst (0 : VVal .unsigned 4) fun t prev =>
        vif (!ᵥ (inp.hold t)) (prev + (1 : VVal .unsigned 4)) prev

    -- [S6] 异步低有效复位累加器 `always @(posedge clk or negedge arst_n)` + 左值拼接 `{wrap, acc} <= ...`
    let acc_pair : Signal (VVal .unsigned 1 × VVal .unsigned 4) :=
      always_posedge_rstn inp.arst_n ((0 : VVal .unsigned 1), (0 : VVal .unsigned 4)) fun t prev =>
        let sum5 : VVal .unsigned 5 :=
          ((0 : VVal .unsigned 1) ++ prev.2) + ((0 : VVal .unsigned 1) ++ (beacon_lfsr t))
        VVal.splitHiLo 1 4 sum5
    let out_arstn_wrap : reg 1 := fun t => (acc_pair t).1
    let out_arstn_acc  : reg 4 := fun t => (acc_pair t).2

    -- [S7] 下降沿触发反相快照寄存器 `always @(negedge clk)`
    let out_negedge_snap : reg 4 :=
      always_negedge (fun t _ =>
        vif (inp.sync_rst t) (0xF : VVal .unsigned 4) (~~~(beacon_lfsr t)))

    { out_beacon_lfsr, out_arst_cnt, out_arstn_acc, out_arstn_wrap, out_negedge_snap }

/-! ### 形式化验证：无限时域 LFSR 永不死锁不变式与异步双复位即刻清零定理（零 `sorry`） -/

/-- 单拍保持性引理：任意非零二值 4-bit LFSR 状态在二值控制信号 `sr, hd` 下经单拍转移后仍为非零二值状态。 -/
theorem lfsr_step_preserves_nonzero (sr hd : VVal .unsigned 1) (q : VVal .unsigned 4)
    (hsr : sr.isTwoState = true) (hhd : hd.isTwoState = true)
    (hq2 : q.isTwoState = true) (hqnz : (q.valOf != 0#4) = true) :
    let q' := vif sr (0b1001 : VVal .unsigned 4) (vif (!ᵥ hd) ((q⟦2 : 0⟧) ++ ((q⟦3⟧) ^^^ (q⟦2⟧))) q)
    q'.isTwoState = true ∧ (q'.valOf != 0#4) = true := by
  revert hsr hhd hq2 hqnz
  rcases sr with ⟨⟨srv, srx⟩⟩
  rcases hd with ⟨⟨hdv, hdx⟩⟩
  rcases q  with ⟨⟨qv, qx⟩⟩
  intro hsr hhd hq2 hqnz
  v05_decide

/-- 定理 1（无限时钟周期全局活性不变式 — 自激 LFSR 永不退化为全 `0` 死锁态！）：
    只要 `sync_rst` 与 `hold` 为正常二值控制信号，从上电 `t = 0` 起直至**任意无限周期 `∀ t : Nat`**，
    自激信标输出 `u.out_beacon_lfsr t` 恒为非零二值状态（`valOf != 0#4`）！ -/
theorem st04_beacon_lfsr_never_locks_up_invariant (inp : St04In)
    (h_sr2 : ∀ t, (inp.sync_rst t).isTwoState = true)
    (h_hd2 : ∀ t, (inp.hold t).isTwoState = true) :
    let u := Module.instantiate "u_st04" st04_seq_clocks_resets_and_beacon inp
    ∀ t : Nat, (u.out_beacon_lfsr t).isTwoState = true ∧ (u.out_beacon_lfsr t).valOf != 0#4 := by
  dsimp only [Module.instantiate, st04_seq_clocks_resets_and_beacon, assign]
  simp only [VVal.assignTo_self]
  intro t
  -- 调用 `always_posedge_invariant` 将无限周期归纳证明归约为第 0 拍初值检验与单拍保持引理 `lfsr_step_preserves_nonzero`
  exact always_posedge_invariant
    (fun q => q.isTwoState = true ∧ (q.valOf != 0#4) = true)
    (lfsrNext inp)
    (0b1001 : VVal .unsigned 4)
    0
    (by simp [always_posedge_zero])
    (fun k _ ⟨hq2, hqnz⟩ =>
      lfsr_step_preserves_nonzero (inp.sync_rst k) (inp.hold k) _ (h_sr2 k) (h_hd2 k) hq2 hqnz)
    t (Nat.zero_le t)

/-- 定理 2（异步高有效 `arst = 1` 与异步低有效 `arst_n = 0` 当拍零延迟立即生效规格）：
    在任意周期 `t`（无论 `t = 0` 还是 `t = k + 1`），只要当拍 `arst t = 1` 且 `arst_n t = 0`，
    无需等待下一拍时钟沿，`out_arst_cnt t`、`out_arstn_acc t` 与 `out_arstn_wrap t` 在第 `t` 拍立即归零！ -/
theorem st04_dual_async_resets_immediate_spec (inp : St04In) (t : Nat)
    (h_arst  : inp.arst t = 1)
    (h_arstn : inp.arst_n t = 0) :
    let u := Module.instantiate "u_st04" st04_seq_clocks_resets_and_beacon inp
    u.out_arst_cnt t   = 0 ∧
    u.out_arstn_acc t  = 0 ∧
    u.out_arstn_wrap t = 0 := by
  dsimp only [Module.instantiate, st04_seq_clocks_resets_and_beacon]
  cases t with
  | zero =>
    simp only [always_posedge_rst_zero, always_posedge_rstn_zero, applyAsyncRst, h_arst, h_arstn]
    v05_decide [MuxMergeable.mux4]
  | succ k =>
    simp [always_posedge_rst_succ, always_posedge_rstn_succ, h_arst, h_arstn]
    exact ⟨rfl, rfl⟩

end SyntaxTests.St04SeqClocksResetsAndBeacon
