/-
  GoldenCases.ServBufreg
  第 0 阶段黄金测例 5：对照开源模块 `cases/verilog/serv_bufreg.v`（Olof Kindgren `SERV` RISC-V CPU，ISC）。
  核心语义覆盖：
  - `generate if (W == 1) ... else if (W == 4)` 分支内的**局部作用域寄存器**（`reg [1:0] lsb`, `reg [2:0] data_tail`）；
  - 双区间分裂寄存器移位更新（`data[31:2] <= ...` 与 `data[1:0] <= ...`）；
  - 动态变量索引升序部分选择 `muxdata[{1'b0, shift_amount} +: W]`；
  - 形式化验证定理：
    1. 总线字地址对齐安全不变式：对任意四态状态（含上电 `'bx`），`o_dbus_adr[1:0] == 2'b00` 恒成立，且 `MDU & i_mdu_op` 时强制 `o_lsb = 2'b00`；
    2. `W = 1` 双分裂切片更新等价于完整的 32 位逻辑右移（`>>> 1`）与算术右移（`sshiftRight 1`）；
    3. `W = 4` 四比特移位与动态 `+:` 桶形抽头对齐定理：非移位指令（`i_shift_op = 0`）精确抽取 `data[3:0]`，右移指令精确按 `i_shamt[1:0]` 跨字节/半字节边界抽取 4-bit 窗口！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.ServBufreg

/-! ### 1. 通用输入/输出端口束结构体（参数化切片宽度 `W`） -/

structure BufregIn (W : parameter := 1) where
  i_cnt0           : VVal .unsigned 1
  i_cnt1           : VVal .unsigned 1
  i_cnt_done       : VVal .unsigned 1
  i_en             : VVal .unsigned 1
  i_init           : VVal .unsigned 1
  i_mdu_op         : VVal .unsigned 1
  i_rs1_en         : VVal .unsigned 1
  i_imm_en         : VVal .unsigned 1
  i_clr_lsb        : VVal .unsigned 1
  i_shift_op       : VVal .unsigned 1
  i_right_shift_op : VVal .unsigned 1
  i_shamt          : VVal .unsigned 3
  i_sh_signed      : VVal .unsigned 1
  i_rs1            : VVal .unsigned W
  i_imm            : VVal .unsigned W

structure BufregOut (W : parameter := 1) where
  o_lsb      : VVal .unsigned 2
  o_q        : VVal .unsigned W
  o_dbus_adr : VVal .unsigned 32
  o_ext_rs1  : VVal .unsigned 32
  deriving DecidableEq, Repr

/-! ### 2. `W = 1` 生成分支实例 `serv_bufreg_w1` -/

structure BufregStateW1 where
  c_r  : VVal .unsigned 1
  data : VVal .unsigned 32
  deriving DecidableEq, Repr

instance : HasInitX BufregStateW1 where
  initX := { c_r := HasInitX.initX, data := HasInitX.initX }

def serv_bufreg_w1 (MDU : VVal .unsigned 1 := 0) :
    VModule (BufregIn 1) BufregStateW1 (BufregOut 1) :=
  VModule.mkSeq fun s inp =>
    -- 对照: assign clr_lsb[0] = i_cnt0 & i_clr_lsb;
    let clr_lsb : VVal .unsigned 1 := inp.i_cnt0 &&& inp.i_clr_lsb

    -- 对照: assign {c, q} = {1'b0, (i_rs1 & {1{i_rs1_en}})} + {1'b0, (i_imm & {1{i_imm_en}} & ~clr_lsb)} + c_r;
    let term1 : VVal .unsigned 2 := (0 : VVal .unsigned 1) ++ (inp.i_rs1 &&& inp.i_rs1_en)
    let term2 : VVal .unsigned 2 := (0 : VVal .unsigned 1) ++ (inp.i_imm &&& inp.i_imm_en &&& (~~~clr_lsb))
    let sum2  : VVal .unsigned 2 := VVal.add3Ctx term1 term2 s.c_r 2
    let (c, q) := VVal.splitHiLo 1 1 sum2

    -- 对照: c_r[0] <= c & i_en;
    let next_c_r : VVal .unsigned 1 := c &&& inp.i_en

    -- 对照:
    -- if (i_en)
    --    data[31:2] <= {i_init ? q : {1{data[31] & i_sh_signed}}, data[31:3]};
    -- if (i_init ? (i_cnt0 | i_cnt1) : i_en)
    --    data[1:0] <= {i_init ? q : data[2], data[1]};
    let fill_hi    : VVal .unsigned 1 := inp.i_init ?ᵥ q : (s.data⟦31⟧ &&& inp.i_sh_signed)
    let hi_shifted : VVal .unsigned 30 := fill_hi ++ s.data⟦31 : 3⟧
    let data_after_hi : VVal .unsigned 32 :=
      inp.i_en ?ᵥ VVal.updateHiLo 31 2 s.data hi_shifted : s.data

    let lo_en      : VVal .unsigned 1 := inp.i_init ?ᵥ (inp.i_cnt0 ||| inp.i_cnt1) : inp.i_en
    let fill_lo    : VVal .unsigned 1 := inp.i_init ?ᵥ q : s.data⟦2⟧
    let lo_shifted : VVal .unsigned 2 := fill_lo ++ s.data⟦1⟧
    let next_data  : VVal .unsigned 32 :=
      lo_en ?ᵥ VVal.updateHiLo 1 0 data_after_hi lo_shifted : data_after_hi

    -- 对照: assign o_lsb      = (MDU & i_mdu_op) ? 2'b00 : data[1:0];
    --       assign o_q        = data[0] & {1{i_en}};
    --       assign o_dbus_adr = {data[31:2], 2'b00};
    --       assign o_ext_rs1  = data;
    let o_lsb      : VVal .unsigned 2  := (MDU &&& inp.i_mdu_op) ?ᵥ (0 : VVal .unsigned 2) : s.data⟦1 : 0⟧
    let o_q        : VVal .unsigned 1  := s.data⟦0⟧ &&& inp.i_en
    let o_dbus_adr : VVal .unsigned 32 := s.data⟦31 : 2⟧ ++ (0 : VVal .unsigned 2)

    ( { c_r := next_c_r, data := next_data },
      { o_lsb := o_lsb, o_q := o_q, o_dbus_adr := o_dbus_adr, o_ext_rs1 := s.data } )

/-! ### 3. `W = 4` 生成分支实例 `serv_bufreg_w4`（含分支局部寄存器与 `+:` 动态切片） -/

structure BufregStateW4 where
  c_r       : VVal .unsigned 4
  data      : VVal .unsigned 32
  lsb       : VVal .unsigned 2  -- `gen_lsb_w_4` 分支局部寄存器
  data_tail : VVal .unsigned 3  -- `gen_lsb_w_4` 分支局部寄存器 (`reg [W-2:0] data_tail`)
  deriving DecidableEq, Repr

instance : HasInitX BufregStateW4 where
  initX :=
    { c_r := HasInitX.initX
      data := HasInitX.initX
      lsb := HasInitX.initX
      data_tail := HasInitX.initX }

def serv_bufreg_w4 (MDU : VVal .unsigned 1 := 0) :
    VModule (BufregIn 4) BufregStateW4 (BufregOut 4) :=
  VModule.mkSeq fun s inp =>
    -- 对照: assign clr_lsb[0] = i_cnt0 & i_clr_lsb; assign clr_lsb[3:1] = 3'b000;
    let clr_lsb : VVal .unsigned 4 := (0 : VVal .unsigned 3) ++ (inp.i_cnt0 &&& inp.i_clr_lsb)

    -- 对照: assign {c, q} = {1'b0, (i_rs1 & {4{i_rs1_en}})} + {1'b0, (i_imm & {4{i_imm_en}} & ~clr_lsb)} + c_r;
    let term1 : VVal .unsigned 5 := (0 : VVal .unsigned 1) ++ (inp.i_rs1 &&& repBit 4 inp.i_rs1_en)
    let term2 : VVal .unsigned 5 := (0 : VVal .unsigned 1) ++ (inp.i_imm &&& repBit 4 inp.i_imm_en &&& (~~~clr_lsb))
    let sum5  : VVal .unsigned 5 := VVal.add3Ctx term1 term2 s.c_r 5
    let (c, q) := VVal.splitHiLo 1 4 sum5

    -- 对照: c_r <= 4'b0000; c_r[0] <= c & i_en;
    let next_c_r : VVal .unsigned 4 := VVal.updateBit 0 (0 : VVal .unsigned 4) (c &&& inp.i_en)

    -- 对照:
    -- wire [2:0] shift_amount =
    --    !i_shift_op      ? 3'd3 :
    --    i_right_shift_op ? (3'd3 + {1'b0, i_shamt[1:0]}) :
    --                       ({1'b0, ~i_shamt[1:0]});
    let sh_low2 : VVal .unsigned 2 := inp.i_shamt⟦1 : 0⟧
    let shift_amount : VVal .unsigned 3 :=
      (!ᵥ inp.i_shift_op) ?ᵥ (3 : VVal .unsigned 3) :
        (inp.i_right_shift_op ?ᵥ ((3 : VVal .unsigned 3) + ((0 : VVal .unsigned 1) ++ sh_low2)) :
          ((0 : VVal .unsigned 1) ++ (~~~sh_low2)))

    -- 对照:
    -- if (i_en) if (i_cnt0) lsb <= q[1:0];
    -- if (i_en) data <= {i_init ? q : {4{i_sh_signed & data[31]}}, data[31:4]};
    -- if (i_en) data_tail <= data[3:1] & {3{~i_cnt_done}};
    let next_lsb : VVal .unsigned 2 :=
      inp.i_en ?ᵥ (inp.i_cnt0 ?ᵥ q⟦1 : 0⟧ : s.lsb) : s.lsb
    let fill4 : VVal .unsigned 4 :=
      inp.i_init ?ᵥ q : repBit 4 (inp.i_sh_signed &&& s.data⟦31⟧)
    let next_data : VVal .unsigned 32 :=
      inp.i_en ?ᵥ (fill4 ++ s.data⟦31 : 4⟧) : s.data
    let next_tail : VVal .unsigned 3 :=
      inp.i_en ?ᵥ (s.data⟦3 : 1⟧ &&& repBit 3 (~~~inp.i_cnt_done)) : s.data_tail

    -- 对照: wire [9:0] muxdata = {data[6:0], data_tail};
    --       wire [3:0] muxout  = muxdata[{1'b0, shift_amount} +: 4];
    -- 硬件原理：`muxdata` 将当前半字节及下一高半字节低 3 位 `data[6:0]`（位于 `[9:3]`）与上一拍缓存的低 3 位 `data_tail`（位于 `[2:0]`）拼成 10-bit 滑窗：
    --   • 非移位指令 (`shift_amount = 3`)：取 `muxdata[3 +: 4] = muxdata[6:3] = data[3:0]`（原样输出当前最低半字节）；
    --   • 右移指令   (`shift_amount = 3 + shamt[1:0]`)：从 `data[6:0]` 中按 `0..3` 位偏移向右预取跨半字节边界的 4 位；
    --   • 左移指令   (`shift_amount = ~shamt[1:0] = 3 - shamt[1:0]`)：结合 `data_tail` 向低位拼接上一拍残余位完成子半字节左移！
    let muxdata : VVal .unsigned 10 := s.data⟦6 : 0⟧ ++ s.data_tail
    let muxidx  : VVal .unsigned 4  := (0 : VVal .unsigned 1) ++ shift_amount
    let muxout  : VVal .unsigned 4  := muxdata⟦muxidx +: 4⟧

    let o_lsb      : VVal .unsigned 2  := (MDU &&& inp.i_mdu_op) ?ᵥ (0 : VVal .unsigned 2) : s.lsb
    let o_q        : VVal .unsigned 4  := inp.i_en ?ᵥ muxout : (0 : VVal .unsigned 4)
    let o_dbus_adr : VVal .unsigned 32 := s.data⟦31 : 2⟧ ++ (0 : VVal .unsigned 2)

    ( { c_r := next_c_r, data := next_data, lsb := next_lsb, data_tail := next_tail },
      { o_lsb := o_lsb, o_q := o_q, o_dbus_adr := o_dbus_adr, o_ext_rs1 := s.data } )

/-! ### 4. 形式化功能规格证明（零 `sorry`） -/

/-- 规格定理 1（32 位字地址恒对齐与 MDU 掩码安全不变式）：
    无论内部 `data` 是否包含上电未知态 `'bx`，输出数据总线地址 `o_dbus_adr` 的低 2 位恒为确定 `2'b00`，
    且当 `MDU = 1` 且 `i_mdu_op = 1` 时 `o_lsb` 强制归零 `2'b00`。 -/
theorem serv_bufreg_w1_alignment_spec (s : BufregStateW1) (inp : BufregIn 1) :
    ((serv_bufreg_w1 1).out s inp).o_dbus_adr⟦1 : 0⟧ = 0 ∧
    (inp.i_mdu_op = 1 → ((serv_bufreg_w1 1).out s inp).o_lsb = 0) := by
  rcases s with ⟨⟨⟨crv, crx⟩⟩, ⟨⟨dv, dx⟩⟩⟩
  rcases inp with ⟨c0, c1, cd, en, init, mdu, r1e, ime, cl, so, rso, sh, shs, r1, im⟩
  constructor
  · dsimp [serv_bufreg_w1]
    v05_decide
  · intro hm
    subst hm
    dsimp [serv_bufreg_w1]
    v05_decide

/-- 规格定理 2（`W = 1` 双分裂切片寄存器更新与 32 位逻辑/算术右移严格等价）：
    在串行移位阶段（`i_en = 1, i_init = 0`），分别覆写 `data[31:2]` 与 `data[1:0]` 的两段 RTL 逻辑，
    拼接后在 `i_sh_signed = 0` 时严格等于 32 位逻辑右移 `data >>> 1`，
    在 `i_sh_signed = 1` 时严格等于 32 位算术右移 `data.sshiftRight 1`！ -/
theorem serv_bufreg_w1_shift_spec (s : BufregStateW1) (inp : BufregIn 1)
    (h_en   : inp.i_en = 1)
    (h_init : inp.i_init = 0)
    (h_d2   : s.data.isTwoState = true)
    (h_sh2  : inp.i_sh_signed.isTwoState = true) :
    let s' := (serv_bufreg_w1 0).step s inp
    s'.data.isTwoState = true ∧
    s'.data.valOf =
      (bif inp.i_sh_signed.valOf == 1#1
       then s.data.valOf.sshiftRight 1
       else s.data.valOf >>> 1) := by
  revert h_d2
  rcases s with ⟨⟨⟨crv, crx⟩⟩, ⟨⟨dv, dx⟩⟩⟩
  revert h_en h_init h_sh2
  rcases inp with ⟨c0, c1, cd, en, init, mdu, r1e, ime, cl, so, rso, sh, ⟨⟨ssv, ssx⟩⟩, r1, im⟩
  intro h_en h_init h_sh2 h_d2
  subst h_en; subst h_init
  dsimp [serv_bufreg_w1] at *
  v05_decide

/-- 规格定理 3（`W = 4` 动态 `+:` 桶形抽头与 4-bit 步进移位精确规格）：
    在 `W = 4` 使能非初始化拍（`i_en = 1, i_init = 0`）：
    1. 32 位缓冲器单拍精确执行 4-bit 逻辑/算术右移；
    2. 当非移位指令（`i_shift_op = 0`）时，动态部分选择 `muxdata[{1'b0, shift_amount} +: 4]` 精确抽出 `s.data[3:0]`；
    3. 当执行右移（`i_shift_op = 1, i_right_shift_op = 1`）时，动态 `+:` 抽头精确从 `s.data[6:0]` 中按子半字节偏移 `i_shamt[1:0]` 抽出对齐的 4-bit 切片 `(s.data >>> i_shamt[1:0])[3:0]`！ -/
theorem serv_bufreg_w4_plus_slice_and_shift_spec (s : BufregStateW4) (inp : BufregIn 4)
    (h_en    : inp.i_en = 1)
    (h_init  : inp.i_init = 0)
    (h_d2    : s.data.isTwoState = true)
    (h_t2    : s.data_tail.isTwoState = true)
    (h_sh2   : inp.i_shamt.isTwoState = true)
    (h_ss2   : inp.i_sh_signed.isTwoState = true) :
    let (s', out) := (serv_bufreg_w4 0).eval s inp
    s'.data.valOf =
      (bif inp.i_sh_signed.valOf == 1#1
       then s.data.valOf.sshiftRight 4
       else s.data.valOf >>> 4) ∧
    (inp.i_shift_op = 0 → out.o_q = s.data⟦3 : 0⟧) ∧
    (inp.i_shift_op = 1 → inp.i_right_shift_op = 1 →
      out.o_q.valOf = ((s.data.valOf >>> (inp.i_shamt.valOf.extractLsb' 0 2)) ).extractLsb' 0 4) := by
  revert h_d2 h_t2
  rcases s with ⟨⟨⟨crv, crx⟩⟩, ⟨⟨dv, dx⟩⟩, ⟨⟨lv, lx⟩⟩, ⟨⟨tv, tx⟩⟩⟩
  revert h_en h_init h_sh2 h_ss2
  rcases inp with ⟨c0, c1, cd, en, init, mdu, r1e, ime, cl, so, rso, ⟨⟨shv, shx⟩⟩, ⟨⟨ssv, ssx⟩⟩, r1, im⟩
  intro h_en h_init h_sh2 h_ss2 h_d2 h_t2
  subst h_en; subst h_init
  refine ⟨?_, ?_, ?_⟩
  · dsimp [serv_bufreg_w4] at *
    v05_decide
  · intro hso; subst hso
    dsimp [serv_bufreg_w4] at *
    v05_decide
  · intro hso hrso; subst hso; subst hrso
    v05_decide [serv_bufreg_w4]

end GoldenCases.ServBufreg
