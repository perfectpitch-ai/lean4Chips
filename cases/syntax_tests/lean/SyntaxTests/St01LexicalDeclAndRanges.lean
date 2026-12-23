/-
  SyntaxTests.St01LexicalDeclAndRanges
  极端语法测试模块 01：对照 `cases/syntax_tests/verilog/st01_lexical_decl_and_ranges.v`
  覆盖要点：
  - [S1] 预处理器无参宏、带参宏与条件编译（Elaboration 后映射为编译期常量/纯内联函数）
  - [S2] Verilog-1995 非 ANSI 传统端口列表归一化为原名 `wire` 端口结构体，含八进制 `0o125` 与有符号十进制 `-8'sd5`
  - [S3] 大端升序向量 `wire [0:7] asc_bus`（索引 `0` 为 MSB，索引 `7` 为 LSB）
  - [S4] Verilog-2005 `uwire` 单驱动线网与非零偏移降序范围 `[11:4]`
  - [S5] 与所有输出端口完全无关的内部孤立死代码逻辑 `orphan_dead_calc`
  - [S6..S9] 大端切片 `sliceAsc`、非零偏移切片 `sliceDescOff`、动态越界产 `'bx` 位选择与零输入依赖常量输出
-/
import Verilog05.Prelude

open Verilog05

namespace SyntaxTests.St01LexicalDeclAndRanges

-- [S1] 预处理宏展开结果：`TAG_BIN = 8'b1010_0101`、带参宏 `MIX_XOR(a, b)` 与条件编译分支 `ACTIVE_MASK = 8'h5A`
@[simp] def TAG_BIN : VVal .unsigned 8 := 0b1010_0101
@[simp] def mixXor (a b : VVal .unsigned 8) : VVal .unsigned 8 := a ^^^ b
@[simp] def ACTIVE_MASK : VVal .unsigned 8 := 0x5A

-- [S2] 非 ANSI 传统模块头与模块体内端口声明归一化为标准输入/输出 `wire` 信号束
structure St01In where
  in_byte : wire 8
  dyn_idx : wire 4

structure St01Out where
  out_asc_hi    : wire 4
  out_asc_lsb   : wire 1
  out_off_mid   : wire 4
  out_dyn_bit   : wire 1
  out_const_tag : wire 8

def st01_lexical_decl_and_ranges
    (EXTRA_K : parameter (VVal .unsigned 8) := 0o125) :
    Module St01In St01Out :=
  let NEG_FIVE : localparam (VVal .signed 8) := VVal.ofInt 8 .signed (-5)
  Module.mk fun inp =>
    -- [S3] 大端升序向量 `wire [0:7] asc_bus = in_byte;`
    let asc_bus : wire 8 := assign inp.in_byte

    -- [S4] Verilog-2005 `uwire [11:4] off_bus = MIX_XOR(in_byte, ACTIVE_MASK);`
    let off_bus : uwire 8 := assign (fun t => mixXor (inp.in_byte t) ACTIVE_MASK)

    -- [S5] 内部孤立死逻辑 `wire [15:0] orphan_dead_calc = {8'o252, 8'd170} + 16'hCAFE;`（不驱动任何输出端口）
    let _orphan_dead_calc : wire 16 :=
      assign (fun _ => (((0o252 : VVal .unsigned 8) ++ (170 : VVal .unsigned 8)) + (0xCAFE : VVal .unsigned 16)))

    -- [S6] 大端升序部分选择 `asc_bus[0:3]`（取高 4 位 MSB）与单比特选择 `asc_bus[7]`（取最低位 LSB）
    let out_asc_hi  : wire 4 := assign (fun t => VVal.sliceAsc 7 0 3 (asc_bus t))
    let out_asc_lsb : wire 1 := assign (fun t => VVal.bitAsc 7 7 (asc_bus t))

    -- [S7] 非零偏移区间选择 `off_bus[9:6]`（对应归一化偏移 `[5:2]`）
    let out_off_mid : wire 4 := assign (fun t => VVal.sliceDescOff 4 9 6 (off_bus t))

    -- [S8] 动态索引单比特读取 `in_byte[dyn_idx]`（越出 `[0, 7]` 或含 `x/z` 时精确返回 `1'bx`）
    let out_dyn_bit : wire 1 := assign (fun t => (inp.in_byte t).bit (inp.dyn_idx t))

    -- [S9] 与输入端口完全无关的多进制/有符号字面量常量表达式 `(TAG_BIN ^ EXTRA_K) + $unsigned(NEG_FIVE)`
    let out_const_tag : wire 8 := assign (fun _ => (TAG_BIN ^^^ EXTRA_K) + vunsigned NEG_FIVE)

    { out_asc_hi, out_asc_lsb, out_off_mid, out_dyn_bit, out_const_tag }

/-! ### 形式化验证与 `iverilog` 向量互锁校验（零 `sorry`） -/

-- 与 `tb_syntax_tests.v` 中 `st01_in = 8'hC3, st01_idx = 4'd11` 逐位对齐校验
#guard
  let inp : St01In := { in_byte := Signal.const 0xC3, dyn_idx := Signal.const 11 }
  let o := (st01_lexical_decl_and_ranges).inst inp
  o.out_asc_hi 0 == 0xC &&
  o.out_asc_lsb 0 == 1 &&
  o.out_off_mid 0 == 0x6 &&
  o.out_dyn_bit 0 == VVal.allX 1 &&
  o.out_const_tag 0 == 0xEB

/-- 定理 1（大端 `[0:7]` 与偏移 `[11:4]` 切片在全四态空间上的精确等价性，含孤立逻辑无干扰证明）：
    对任意周期 `t` 及任意四态输入字节（可含 `x`/`z`！），`asc_bus[0:3]` 恒等于 `in_byte[7:4]`，`asc_bus[7]` 恒等于 `in_byte[0]`，
    `off_bus[9:6]` 恒等于 `(in_byte ^ 8'h5A)[5:2]`，且常量端口恒输出 `8'hEB`！ -/
theorem st01_ranges_and_const_fourstate_spec (inp : St01In) (t : Nat) :
    let u := Module.instantiate "u_st01" st01_lexical_decl_and_ranges inp
    u.out_asc_hi t    = (inp.in_byte t)⟦7 : 4⟧ ∧
    u.out_asc_lsb t   = (inp.in_byte t)⟦0⟧ ∧
    u.out_off_mid t   = ((inp.in_byte t) ^^^ (0x5A : VVal .unsigned 8))⟦5 : 2⟧ ∧
    u.out_const_tag t = (0xEB : VVal .unsigned 8) := by
  dsimp only [Module.instantiate, st01_lexical_decl_and_ranges, assign]
  generalize inp.in_byte t = b
  rcases b with ⟨⟨bv, bx⟩⟩
  v05_decide

/-- 定理 2（动态位选择越界严格产出四态 `1'bx`）：
    当 4-bit 动态索引 `dyn_idx ≥ 8` 时，`in_byte[dyn_idx]` 严格按 IEEE 1364-2005 输出未知态 `1'bx`！ -/
theorem st01_oob_dyn_bit_produces_x (inp : St01In) (t : Nat)
    (h_idx2 : (inp.dyn_idx t).isTwoState = true)
    (h_oob  : (8#4).ule (inp.dyn_idx t).valOf = true) :
    let u := Module.instantiate "u_st01" st01_lexical_decl_and_ranges inp
    u.out_dyn_bit t = VVal.allX 1 := by
  dsimp only [Module.instantiate, st01_lexical_decl_and_ranges, assign]
  revert h_idx2 h_oob
  generalize inp.in_byte t = b
  generalize inp.dyn_idx t = idx
  rcases b   with ⟨⟨bv, bx⟩⟩
  rcases idx with ⟨⟨iv, ix⟩⟩
  intro h_idx2 h_oob
  v05_decide

end SyntaxTests.St01LexicalDeclAndRanges
