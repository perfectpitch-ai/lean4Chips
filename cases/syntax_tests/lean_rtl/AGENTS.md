# `./cases/syntax_tests/lean_rtl/` — 全语法覆盖（可综合极端语法 + 系统调用/不可综合/黑箱 IP）扁平化对译与证明集

本目录为 [`../../../lakefile.toml`](../../../lakefile.toml) 中 `[[lean_lib]] name = "SyntaxTests"` 的源码根目录（`srcDir = "cases/syntax_tests/lean_rtl"`），直接平铺存放全部 10 个 `.lean` 模块（`St01`–`St06` 可综合极端语法 + `Ns01`–`Ns03` 系统调用、不可综合语法、伴随 Debug 分离与黑箱 IP），全部基于 `Verilog05` 底座（`Prelude` + 按需导入 `SysTasks` / `NonSynth`）构建，通过 `#guard` 与 `iverilog -g2005` 互锁及零 `sorry` 形式化定理证明。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 模块文件与形式化定理清单

| Lean 4 文件 | 对照 Verilog RTL | 已证核心定理与互锁检验 |
| :--- | :--- | :--- |
| [`./St01LexicalDeclAndRanges.lean`](./St01LexicalDeclAndRanges.lean) | [`st01_lexical_decl_and_ranges.v`](../rtl/st01_lexical_decl_and_ranges.v) | `st01_ranges_and_const_fourstate_spec`（大端 `[0:7]` 与偏移 `uwire [11:4]` 全四态等价）、`st01_oob_dyn_bit_produces_x`（越界位选产 `1'bx`） |
| [`./St02ExprSignedCtxAndSlices.lean`](./St02ExprSignedCtxAndSlices.lean) | [`st02_expr_signed_ctx_and_slices.v`](../rtl/st02_expr_signed_ctx_and_slices.v) | `st02_unsigned_contagion_and_reduction_duality_spec`（无符号传染铁证与 6 归约互补律）、`st02_safe_sdiv_and_dual_dyn_patch_spec` |
| [`./St03ProcCasesLoopsAndFuncs.lean`](./St03ProcCasesLoopsAndFuncs.lean) | [`st03_proc_cases_loops_and_funcs.v`](../rtl/st03_proc_cases_loops_and_funcs.v) | `st03_clip_bounds_and_stepped_for_spec`（有符号限幅与递减 `for`）、`st03_casez_vs_casex_on_x_input_spec`（`casez` vs `casex` 对 `'bx` 分歧） |
| [`./St04SeqClocksResetsAndBeacon.lean`](./St04SeqClocksResetsAndBeacon.lean) | [`st04_seq_clocks_resets_and_beacon.v`](../rtl/st04_seq_clocks_resets_and_beacon.v) | `st04_beacon_lfsr_never_locks_up_invariant`（无限周期自激 LFSR 永不死锁）、`st04_dual_async_resets_immediate_spec` |
| [`./St05Mem2dAndTribus.lean`](./St05Mem2dAndTribus.lean) | [`st05_mem2d_and_tribus.v`](../rtl/st05_mem2d_and_tribus.v) | `st05_mem2d_raw_and_isolation_spec`（二维 `RegMem` 写后读与异址隔离）、`st05_tribus_resolution_and_contention_spec` |
| [`./St06GenerateAndPortAdaptTop.lean`](./St06GenerateAndPortAdaptTop.lean) | [`st06_generate_and_port_adapt_top.v`](../rtl/st06_generate_and_port_adapt_top.v) | `st06_port_sign_extend_and_trunc_spec`（跨模块端口符号失配扩展与截断）、`st06_naked_generate_for_if_case_spec` |
| [`./Ns01FifoGuard.lean`](./Ns01FifoGuard.lean) | [`ns01_fifo_guard_debug.v`](../rtl/ns01_fifo_guard_debug.v) *(纯硬件核)* | 纯可综合 `ProbedModule` 主硬件定义（仅依赖 `Verilog05.Prelude` + `ProbedModule`，无任何打印副作用污染） |
| [`./Ns01FifoGuardDebug.lean`](./Ns01FifoGuardDebug.lean) | [`ns01_fifo_guard_debug.v`](../rtl/ns01_fifo_guard_debug.v) *(伴随 Debug)* | `DebugSidecar` 按需挂载、`renderConsole` 与 `iverilog` 逐字一致，已证无限周期安全定理 `ns01_legal_protocol_never_stops` 与非空真见证 `ns01_legal_protocol_witness` |
| [`./Ns02SimOnlyLutIp.lean`](./Ns02SimOnlyLutIp.lean) | [`ns02_sim_only_lut_ip.v`](../rtl/ns02_sim_only_lut_ip.v) | `$readmemh`/`$readmemb`（含跳址 `'bx` 与混合 `'bx` 字 `fx`）对拍，以及无源码纯黑箱 IP 基于 `BlackBoxSpec` 的全称量化组合定理 `parent_with_blackbox_twostate_sound` |
| [`./Ns03TbForceAndTask.lean`](./Ns03TbForceAndTask.lean) | [`ns03_tb_force_and_task.v`](../rtl/ns03_tb_force_and_task.v) | `clockGen`、`runClosedLoopTB` 多拍反应式 `task`/`wait`、`withForce` 故障注入与恢复、Postponed 区 `$strobe` 及 `$finish` 全闭环对拍 |
