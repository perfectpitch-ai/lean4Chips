# `./cases/syntax_tests/lean/SyntaxTests/` — 极端语法测试 `Module` 对译与证明集

本目录包含 `SyntaxTests` 库的全部 6 个 Lean 4 模块，均严格自顶向下基于 `Verilog05` 底座（`Module → Logic → Signal → Basic`）构建，保留与 [`../../verilog/`](../../verilog/) 逐句对应的 `[S1]..[S11]` 锚点，并通过 `#guard` 与 `iverilog -g2005` 仿真向量互锁及零 `sorry` 形式化定理证明。

上级入口：[`../AGENTS.md`](../AGENTS.md)

---

## 模块文件与形式化定理清单

| Lean 4 文件 | 对照 Verilog | 已证核心定理与互锁检验 |
| :--- | :--- | :--- |
| [`./St01LexicalDeclAndRanges.lean`](./St01LexicalDeclAndRanges.lean) | [`st01_lexical_decl_and_ranges.v`](../../verilog/st01_lexical_decl_and_ranges.v) | `st01_ranges_and_const_fourstate_spec`（全四态空间大端 `[0:7]` 与偏移 `uwire [11:4]` 切片等价性）、`st01_oob_dyn_bit_produces_x`（越界位选择必产 `1'bx`） |
| [`./St02ExprSignedCtxAndSlices.lean`](./St02ExprSignedCtxAndSlices.lean) | [`st02_expr_signed_ctx_and_slices.v`](../../verilog/st02_expr_signed_ctx_and_slices.v) | `st02_unsigned_contagion_and_reduction_duality_spec`（无符号传染铁证与 6 归约互补律）、`st02_safe_sdiv_and_dual_dyn_patch_spec`（有符号除/余零安全无 `'bx` 与 `+:`/`-:` 双重动态覆写） |
| [`./St03ProcCasesLoopsAndFuncs.lean`](./St03ProcCasesLoopsAndFuncs.lean) | [`st03_proc_cases_loops_and_funcs.v`](../../verilog/st03_proc_cases_loops_and_funcs.v) | `st03_clip_bounds_and_stepped_for_spec`（`clip_s8` 有符号限幅区间与递减 `for` 抽偶位）、`st03_casez_vs_casex_on_x_input_spec`（`casez` 与 `casex` 对 `'bx` 输入的本质分歧证明） |
| [`./St04SeqClocksResetsAndBeacon.lean`](./St04SeqClocksResetsAndBeacon.lean) | [`st04_seq_clocks_resets_and_beacon.v`](../../verilog/st04_seq_clocks_resets_and_beacon.v) | `st04_beacon_lfsr_never_locks_up_invariant`（无限周期 `∀ t` 自激 LFSR 永不死锁归纳不变式）、`st04_dual_async_resets_immediate_spec`（异步高/低双复位当拍零延迟归零） |
| [`./St05Mem2dAndTribus.lean`](./St05Mem2dAndTribus.lean) | [`st05_mem2d_and_tribus.v`](../../verilog/st05_mem2d_and_tribus.v) | `st05_mem2d_raw_and_isolation_spec`（二维 `RegMem` 跨拍写后读命中与异址无干扰隔离）、`st05_tribus_resolution_and_contention_spec`（`triBus` 高阻、单驱透传与双驱冲突逐位产 `'bx`） |
| [`./St06GenerateAndPortAdaptTop.lean`](./St06GenerateAndPortAdaptTop.lean) | [`st06_generate_and_port_adapt_top.v`](../../verilog/st06_generate_and_port_adapt_top.v) | `st06_port_sign_extend_and_trunc_spec`（跨模块端口符号失配有符号扩展与双向截断定理）、`st06_naked_generate_for_if_case_spec`（裸 `generate for/if/case` 多通道变换规格） |
