/-
  SyntaxTests.St06GenerateAndPortAdaptTop
  极端语法测试模块 06：对照 `cases/syntax_tests/verilog/st06_generate_and_port_adapt_top.v`
  覆盖要点：
  - [S1] 参数化子模块 `st06_bias_sub #(W, BIAS)`（无符号输入端口 `x_u`、有符号输出端口 `y_s` 及可悬空端口 `unused_parity`）
  - [S2..S3] `$clog2(DEPTH)`（`clog2`）与幂运算 `2 ** EXP`（`vpow`）位宽与常量折叠
  - [S4] Verilog-2005 省略外层 `generate` 关键字的裸 `for (genvar g ...)` + 嵌套 `if (USE_INV)`
  - [S5] 编译期多路生成块 `generateCase MUX_MODE`
  - [S6..S7] **IEEE 1364-2005 第 12.3.3 节跨模块端口位宽与符号失配连接验证**：
    • 4-bit `signed` 实参接入 6-bit `unsigned` 形参 → 按实参有符号扩展至 6-bit 再重标为无符号（`-3 ↦ 61`）！
    • 7-bit `signed` 子模块输出接入 10-bit `unsigned` 父线网 → 按子模块输出有符号扩展至 10-bit！
    • `defparam` 参数覆写 + 8→6 输入截断与 7→4 输出截断 + `.unused_parity()` 悬空输出端口！
-/
import Verilog05.Prelude

open Verilog05

namespace SyntaxTests.St06GenerateAndPortAdaptTop

/-! ### [S1] 参数化子模块 `st06_bias_sub` -/

structure St06SubIn (W : parameter := 6) where
  x_u : wire W

structure St06SubOut (W : parameter := 6) where
  y_s           : wire (1 + W) .signed
  unused_parity : wire 1

def st06_bias_sub
    (W : parameter := 6)
    (BIAS : parameter (VVal .signed 8) := VVal.ofInt 8 .signed (-2)) :
    Module (St06SubIn W) (St06SubOut W) :=
  Module.mk fun inp =>
    let x_s    : wire (1 + W) .signed := assign (fun t => vsigned ((0 : VVal .unsigned 1) ++ (inp.x_u t))) (1 + W) .signed
    let bias_s : wire (1 + W) .signed := assign (fun _ => BIAS) (1 + W) .signed
    let y_s    : wire (1 + W) .signed := assign (fun t => (x_s t) + (bias_s t)) (1 + W) .signed
    let unused_parity : wire 1        := assign (fun t => ^ᵥ (inp.x_u t))
    { y_s, unused_parity }

/-! ### [S2..S7] 顶层生成块与跨模块端口失配适配模块 `st06_generate_and_port_adapt_top` -/

structure St06TopIn (LANES : parameter := 3) where
  s_narrow4    : wire 4 .signed
  u_wide8      : wire 8
  packed_lanes : wire (LANES * 4)

structure St06TopOut (DEPTH : parameter := 12) (LANES : parameter := 3) where
  out_clog2_probe      : wire (clog2 DEPTH)
  out_pow_probe        : wire 8
  out_gen_lanes        : wire (LANES * 4)
  out_gen_case         : wire 8
  out_sub_sign_ext_u10 : wire 10
  out_sub_trunc_u4     : wire 4

def st06_generate_and_port_adapt_top
    (DEPTH    : parameter := 12)
    (EXP      : parameter := 3)
    (LANES    : parameter := 3)
    (USE_INV  : parameter Bool := true)
    (MUX_MODE : parameter Nat := 2) :
    Module (St06TopIn LANES) (St06TopOut DEPTH LANES) :=
  let ADDR_W : localparam := clog2 DEPTH
  let POW_V  : localparam := vpow 2 EXP
  Module.mk fun inp =>
    -- [S3] `$clog2(12) = 4` 与 `2 ** 3 = 8` 常量探针输出
    let out_clog2_probe : wire ADDR_W := assign (fun _ => VVal.ofBV (s := .unsigned) (BitVec.ofNat ADDR_W ADDR_W))
    let out_pow_probe   : wire 8      := assign (fun _ => VVal.ofBV (s := .unsigned) (BitVec.ofNat 8 POW_V))

    -- [S4] 裸 `generate for` + 嵌套 `generateIf USE_INV`
    let out_gen_lanes : wire (LANES * 4) :=
      assign fun t =>
        generateFold LANES (0 : VVal .unsigned (LANES * 4)) fun (g : genvar) acc =>
          let gNat := g.toNat
          let slice_g : VVal .unsigned 4 := (inp.packed_lanes t).slice (gNat * 4) 4
          let lane_val : VVal .unsigned 4 :=
            generateIf USE_INV ((~~~slice_g) + (OfNat.ofNat gNat : VVal .unsigned 4)) slice_g
          acc.updateSlice (gNat * 4) 4 lane_val

    -- [S5] 裸 `generate case (MUX_MODE)` 编译期数据通路选择
    let out_gen_case : wire 8 :=
      generateCase MUX_MODE
        [ (0, assign inp.u_wide8),
          (1, assign (fun t => ~~~(inp.u_wide8 t))) ]
        (assign (fun t => (((inp.u_wide8 t)⟦3 : 0⟧) ++ ((inp.u_wide8 t)⟦7 : 4⟧)) ^^^ (0x3C : VVal .unsigned 8)))

    -- [S6] 子模块例化 #1（验证 `portWire` 遵循 IEEE 1364 Sec 12.3.3 的有符号扩展规则 + `.unused_parity()` 悬空忽略）：
    -- `inp.s_narrow4` 为 4-bit `.signed` -> `portWire 6 .unsigned` 自动做 4→6 **符号扩展**再标记为 `.unsigned`！
    -- `u_sub_ext.y_s` 为 7-bit `.signed` -> `portWire 10 .unsigned` 自动做 7→10 **符号扩展**再标记为 `.unsigned`！
    let u_sub_ext :=
      Module.instantiate "u_sub_ext"
        (st06_bias_sub 6 (VVal.ofInt 8 .signed (-2)))
        { x_u := portWire 6 .unsigned inp.s_narrow4 }
    let out_sub_sign_ext_u10 : wire 10 := portWire 10 .unsigned u_sub_ext.y_s

    -- [S7] 子模块例化 #2（`defparam u_sub_trunc.BIAS = 8'sd5` + 输入 8→6 截断与输出 7→4 截断）
    let u_sub_trunc :=
      Module.instantiate "u_sub_trunc"
        (st06_bias_sub 6 (VVal.ofInt 8 .signed 5))
        { x_u := portWire 6 .unsigned inp.u_wide8 }
    let out_sub_trunc_u4 : wire 4 := portWire 4 .unsigned u_sub_trunc.y_s

    { out_clog2_probe, out_pow_probe, out_gen_lanes, out_gen_case,
      out_sub_sign_ext_u10, out_sub_trunc_u4 }

/-! ### 形式化验证与 `iverilog -g2005` 端口扩展规则互锁校验（零 `sorry`） -/

-- 与 `tb_syntax_tests.v` 中 `s_narrow4 = -3` (`10'd59`) 及 `u_wide8 = 8'hD3` (`4'h8`) 完全一致！
#guard
  let inp : St06TopIn 3 :=
    { s_narrow4    := Signal.const (VVal.ofInt 4 .signed (-3))
      u_wide8      := Signal.const 0xD3
      packed_lanes := Signal.const 0x321 }
  let o := (st06_generate_and_port_adapt_top).inst inp
  o.out_clog2_probe 0 == 4 &&
  o.out_pow_probe 0 == 8 &&
  o.out_sub_sign_ext_u10 0 == 59 &&
  o.out_sub_trunc_u4 0 == 0x8

/-- 定理 1（跨模块端口符号失配连接定理 — 严格对齐 IEEE 1364-2005 第 12.3.3 节）：
    对任意二值 4-bit 有符号输入 `s_narrow4` 及 8-bit 无符号输入 `u_wide8`：
    1. `u_sub_ext` 将 `s_narrow4` 先**有符号扩展**为 6 位无符号数 `(s_narrow4.signExtend 6)`，再零扩展至 7 位减 `2`，最后有符号扩展至 10 位；
    2. `u_sub_trunc` 将 `u_wide8` 截断至低 6 位加 `5` 后再截断至低 4 位（等价于 `(u_wide8[3:0] + 5)`）！ -/
theorem st06_port_sign_extend_and_trunc_spec (inp : St06TopIn 3) (t : Nat)
    (h_s2 : (inp.s_narrow4 t).isTwoState = true)
    (h_u2 : (inp.u_wide8 t).isTwoState = true) :
    let u := Module.instantiate "u_st06" (st06_generate_and_port_adapt_top) inp
    (u.out_clog2_probe t).valOf = 4#4 ∧
    (u.out_pow_probe t).valOf = 8#8 ∧
    (u.out_sub_sign_ext_u10 t).valOf =
      (((inp.s_narrow4 t).valOf.signExtend 6).zeroExtend 7 + (-2#7)).signExtend 10 ∧
    (u.out_sub_trunc_u4 t).valOf = ((inp.u_wide8 t).valOf.truncate 4 + 5#4) := by
  dsimp only [Module.instantiate, st06_generate_and_port_adapt_top, st06_bias_sub, portWire, assign]
  revert h_s2 h_u2
  generalize inp.s_narrow4 t = sn
  generalize inp.u_wide8 t   = uw
  rcases sn with ⟨⟨sv, sx⟩⟩
  rcases uw with ⟨⟨uv, ux⟩⟩
  intro h_s2 h_u2
  v05_decide

/-- 定理 2（裸 `generate for/if` 与 `generate case` 多通道并行变换完备性）： -/
theorem st06_naked_generate_for_if_case_spec (inp : St06TopIn 3) (t : Nat)
    (h_p2 : (inp.packed_lanes t).isTwoState = true) :
    let u := Module.instantiate "u_st06" (st06_generate_and_port_adapt_top) inp
    (u.out_gen_lanes t)⟦3  : 0⟧ = ~~~((inp.packed_lanes t)⟦3  : 0⟧) ∧
    (u.out_gen_lanes t)⟦7  : 4⟧ = (~~~((inp.packed_lanes t)⟦7  : 4⟧) + 1) ∧
    (u.out_gen_lanes t)⟦11 : 8⟧ = (~~~((inp.packed_lanes t)⟦11 : 8⟧) + 2) ∧
    u.out_gen_case t = ((((inp.u_wide8 t)⟦3 : 0⟧) ++ ((inp.u_wide8 t)⟦7 : 4⟧)) ^^^ 0x3C) := by
  let pl12 : VVal .unsigned 12 := inp.packed_lanes t
  have h_pl2 : pl12.isTwoState = true := h_p2
  dsimp only [Module.instantiate, st06_generate_and_port_adapt_top, generateCase, generateIf, assign,
              VVal.sliceHiLo]
  change (let g :=
            generateFold 3 (0 : VVal .unsigned 12) fun (g : genvar) acc =>
              let gNat := g.toNat
              let slice_g : VVal .unsigned 4 := pl12.slice (gNat * 4) 4
              acc.updateSlice (gNat * 4) 4 ((~~~slice_g) + (OfNat.ofNat gNat : VVal .unsigned 4))
          (VVal.assignTo 12 .unsigned g).slice 0 4 = ~~~(pl12.slice 0 4) ∧
          (VVal.assignTo 12 .unsigned g).slice 4 4 = (~~~(pl12.slice 4 4) + 1) ∧
          (VVal.assignTo 12 .unsigned g).slice 8 4 = (~~~(pl12.slice 8 4) + 2) ∧
          VVal.assignTo 8 .unsigned (((inp.u_wide8 t).slice 0 4 ++ (inp.u_wide8 t).slice 4 4) ^^^ 0x3C) =
            (((inp.u_wide8 t).slice 0 4 ++ (inp.u_wide8 t).slice 4 4) ^^^ 0x3C))
  revert h_pl2
  generalize pl12 = pl
  generalize inp.u_wide8 t = uw
  rcases pl with ⟨⟨pv, px⟩⟩
  rcases uw with ⟨⟨uv, ux⟩⟩
  intro h_pl2
  v05_decide

end SyntaxTests.St06GenerateAndPortAdaptTop
