/-
  GoldenCases.PriorityEncoder
  第 0 阶段黄金测例 4：对照开源模块 `cases/verilog/priority_encoder.v`（Alex Forencich，MIT）。
  核心语义覆盖：
  - 编译期参数函数 `$clog2(WIDTH)`（`clog2`）与指数运算 `2**LEVELS`（`vpow`）；
  - 二维解包线网数组 `wire [W/2-1:0] stage_valid[LEVELS-1:0]`（`UnpackedArray`）；
  - 多层嵌套 `generate for (genvar l, n)` 平衡二叉树归约与可变宽度切片组装；
  - 形式化验证定理（覆盖 `WIDTH = 4` 与 `WIDTH = 8`、以及 `LSB_HIGH_PRIORITY = false / true` 全部模式）：
    1. `output_valid = 1 ↔ input_unencoded ≠ 0`；
    2. MSB 优先模式（`LSB_HIGH_PRIORITY = false`）：对任意非零输入，`output_unencoded = 1 << output_encoded`
       恰好为输入的最高有效 `1` 位（满足 `(x & u = u) ∧ (x - u < u)`）；
    3. LSB 优先模式（`LSB_HIGH_PRIORITY = true`）：对任意非零输入，`output_unencoded = 1 << output_encoded`
       严格等于最低有效 `1` 位提取公式 `x & (-x)`！
-/
import Verilog05.Prelude

open Verilog05

namespace GoldenCases.PriorityEncoder

/-! ### 1. 派生参数与输出结构体 -/

@[simp] def peLevels (WIDTH : parameter) : localparam :=
  if WIDTH > 2 then clog2 WIDTH else 1

@[simp] def pePaddedW (WIDTH : parameter) : localparam :=
  vpow 2 (peLevels WIDTH)

structure PriorityEncoderOut (WIDTH : parameter) where
  output_valid     : VVal .unsigned 1
  output_encoded   : VVal .unsigned (clog2 WIDTH)
  output_unencoded : VVal .unsigned WIDTH
  deriving DecidableEq, Repr

/-! ### 2. `priority_encoder` 平衡二叉树 `generate` 高可读 RTL 对译 -/

def priority_encoder (WIDTH : parameter := 4) (LSB_HIGH_PRIORITY : parameter Bool := false) :
    VModule (VVal .unsigned WIDTH) Unit (PriorityEncoderOut WIDTH) :=
  let LEVELS : localparam := peLevels WIDTH
  let W      : localparam := pePaddedW WIDTH
  let HALF_W : localparam := W / 2
  VModule.mkComb fun input_unencoded =>
    -- 对照: wire [W-1:0] input_padded = {{W-WIDTH{1'b0}}, input_unencoded};
    let input_padded : VVal .unsigned W := VVal.assignTo W .unsigned input_unencoded

    -- 对照: wire [W/2-1:0] stage_valid[LEVELS-1:0];
    --       wire [W/2-1:0] stage_enc[LEVELS-1:0];
    let init_arr : UnpackedArray LEVELS (VVal .unsigned HALF_W) := UnpackedArray.init 0

    -- Stage 0: 对照 `for (n = 0; n < W/2; n = n + 1) begin : loop_in`
    let (sv0, se0) :=
      generateFold HALF_W ((0 : VVal .unsigned HALF_W), (0 : VVal .unsigned HALF_W))
        (fun (n : genvar) (acc : VVal .unsigned HALF_W × VVal .unsigned HALF_W) =>
          let nNat := n.toNat
          -- assign stage_valid[0][n] = |input_padded[n*2+1:n*2];
          let pair_bits := input_padded⟦nNat * 2 + 1 : nNat * 2⟧
          let v_bit : VVal .unsigned 1 := |ᵥ pair_bits
          -- if (LSB_HIGH_PRIORITY) assign stage_enc[0][n] = !input_padded[n*2+0];
          -- else                   assign stage_enc[0][n] = input_padded[n*2+1];
          let e_bit : VVal .unsigned 1 :=
            generateIf LSB_HIGH_PRIORITY
              (!ᵥ (input_padded⟦nNat * 2⟧))
              (input_padded⟦nNat * 2 + 1⟧)
          (VVal.updateBit nNat acc.1 v_bit, VVal.updateBit nNat acc.2 e_bit))

    let stage_valid_0 := init_arr.setAt 0 sv0
    let stage_enc_0   := init_arr.setAt 0 se0

    -- Stages 1 .. LEVELS-1: 对照 `for (l = 1; l < LEVELS; l = l + 1)`
    -- 每一层 `l` 将上一层 `l - 1` 的相邻子树两两归约合并：
    --   • 第 `l - 1` 层每个节点的局部编码宽度为 `l` 比特，合并后第 `l` 层每个节点的局部编码宽度增长为 `l + 1` 比特；
    --   • 该层共有 `nodes = W / (2 * 2^l)` 个合并节点，最终在 `l = LEVELS - 1` 处收敛为唯一根节点（`n = 0`）。
    let (stage_valid, stage_enc) :=
      generateFold (LEVELS - 1) (stage_valid_0, stage_enc_0)
        (fun (l : genvar) (arrs : UnpackedArray LEVELS (VVal .unsigned HALF_W) ×
                                  UnpackedArray LEVELS (VVal .unsigned HALF_W)) =>
          let lNat   := l.toNat
          let prevV  := arrs.1.getAt (lNat - 1)
          let prevE  := arrs.2.getAt (lNat - 1)
          let nodes  := W / (2 * vpow 2 lNat)
          let (svL, seL) :=
            generateFold nodes ((0 : VVal .unsigned HALF_W), (0 : VVal .unsigned HALF_W))
              (fun (n : genvar) (cur : VVal .unsigned HALF_W × VVal .unsigned HALF_W) =>
                let nNat := n.toNat
                -- assign stage_valid[l][n] = |stage_valid[l-1][n*2+1:n*2];
                -- 只要左右两个子半区（`2n` 低半区或 `2n+1` 高半区）任一有效，合并节点即有效
                let v_bit : VVal .unsigned 1 := |ᵥ (prevV⟦nNat * 2 + 1 : nNat * 2⟧)
                -- 分别取出上一层低半区（`2n`）与高半区（`2n+1`）的 `l` 比特局部索引切片
                let lo_enc : VVal .unsigned lNat := VVal.slice ((nNat * 2) * lNat) lNat prevE
                let hi_enc : VVal .unsigned lNat := VVal.slice ((nNat * 2 + 1) * lNat) lNat prevE
                -- 按优先级方向前置新增最高位：选中低半区则前置 `1'b0` 并拼接 `lo_enc`，选中高半区则前置 `1'b1` 并拼接 `hi_enc`
                let merged_enc : VVal .unsigned (1 + lNat) :=
                  generateIf LSB_HIGH_PRIORITY
                    ((prevV⟦nNat * 2⟧) ?ᵥ ((0 : VVal .unsigned 1) ++ lo_enc) : ((1 : VVal .unsigned 1) ++ hi_enc))
                    ((prevV⟦nNat * 2 + 1⟧) ?ᵥ ((1 : VVal .unsigned 1) ++ hi_enc) : ((0 : VVal .unsigned 1) ++ lo_enc))
                -- 将本节点有效位与 `(l + 1)` 比特编码写入当前层打包向量的对应位置
                ( VVal.updateBit nNat cur.1 v_bit,
                  VVal.updateSlice (nNat * (1 + lNat)) (1 + lNat) cur.2 merged_enc ))
          (arrs.1.setAt lNat svL, arrs.2.setAt lNat seL))
        1

    -- 对照: assign output_valid     = stage_valid[LEVELS-1];
    --       assign output_encoded   = stage_enc[LEVELS-1];
    --       assign output_unencoded = 1 << output_encoded;
    let out_valid : VVal .unsigned 1 := (stage_valid.getAt (LEVELS - 1))⟦0⟧
    let out_enc   : VVal .unsigned (clog2 WIDTH) :=
      VVal.slice 0 (clog2 WIDTH) (stage_enc.getAt (LEVELS - 1))
    let out_unenc : VVal .unsigned WIDTH := (1 : VVal .unsigned WIDTH) <<ᵥ out_enc
    { output_valid := out_valid
      output_encoded := out_enc
      output_unencoded := out_unenc }

/-! ### 3. 形式化功能规格证明（覆盖 `WIDTH = 4` 与 `WIDTH = 8` 及 MSB/LSB 双优先级模式，零 `sorry`） -/

/-- 规格定理 1（`WIDTH = 4, LSB_HIGH_PRIORITY = false` MSB 最高优先级完备性）：
    对所有 4-bit 二值输入 `x`：
    - `output_valid = 1 ↔ x ≠ 0`；
    - 当 `x ≠ 0` 时，`u = output_unencoded = 1 << output_encoded` 是 `x` 中为 `1` 的位（`x & u = u`），
      且 `x` 在 `u` 之上无任何更高位的 `1`（等价于 `x - u < u`）！ -/
theorem priority_encoder_w4_msb_spec (x : VVal .unsigned 4)
    (hx : x.isTwoState = true) :
    let out := (priority_encoder 4 false).run (fun _ => x) 0
    out.output_valid.isTwoState = true ∧
    out.output_encoded.isTwoState = true ∧
    out.output_unencoded.isTwoState = true ∧
    ((out.output_valid.valOf == 1#1) = (x.valOf != 0#4)) ∧
    (x.valOf != 0#4 →
      out.output_unencoded.valOf = (1#4 <<< out.output_encoded.valOf) ∧
      (x.valOf &&& out.output_unencoded.valOf) = out.output_unencoded.valOf ∧
      (x.valOf - out.output_unencoded.valOf).ult out.output_unencoded.valOf = true) := by
  revert hx
  rcases x with ⟨⟨xv, xx⟩⟩
  intro hx
  v05_decide [priority_encoder]

/-- 规格定理 2（`WIDTH = 4, LSB_HIGH_PRIORITY = true` LSB 最高优先级完备性）：
    对所有非零 4-bit 二值输入 `x`，`output_unencoded` 严格等于最低有效 `1` 位提取算子 `x & (-x)`！ -/
theorem priority_encoder_w4_lsb_spec (x : VVal .unsigned 4)
    (hx : x.isTwoState = true) :
    let out := (priority_encoder 4 true).run (fun _ => x) 0
    ((out.output_valid.valOf == 1#1) = (x.valOf != 0#4)) ∧
    (x.valOf != 0#4 →
      out.output_unencoded.valOf = (x.valOf &&& (-x.valOf))) := by
  revert hx
  rcases x with ⟨⟨xv, xx⟩⟩
  intro hx
  v05_decide [priority_encoder]

/-- 规格定理 3（3 层二叉树扩展验证：`WIDTH = 8, LSB_HIGH_PRIORITY = false` MSB 最高优先级完备性）：
    跨越 3 层 `generate` 平衡二叉树，对全部 8-bit 二值输入严格满足最高有效位编码规格！ -/
theorem priority_encoder_w8_msb_spec (x : VVal .unsigned 8)
    (hx : x.isTwoState = true) :
    let out := (priority_encoder 8 false).run (fun _ => x) 0
    ((out.output_valid.valOf == 1#1) = (x.valOf != 0#8)) ∧
    (x.valOf != 0#8 →
      (x.valOf &&& out.output_unencoded.valOf) = out.output_unencoded.valOf ∧
      (x.valOf - out.output_unencoded.valOf).ult out.output_unencoded.valOf = true) := by
  revert hx
  rcases x with ⟨⟨xv, xx⟩⟩
  intro hx
  v05_decide [priority_encoder]

/-- 规格定理 4（3 层二叉树扩展验证：`WIDTH = 8, LSB_HIGH_PRIORITY = true` LSB 最高优先级完备性）：
    跨越 3 层 `generate` 平衡二叉树，对全部非零 8-bit 二值输入严格满足 `output_unencoded = x & (-x)`！ -/
theorem priority_encoder_w8_lsb_spec (x : VVal .unsigned 8)
    (hx : x.isTwoState = true) :
    let out := (priority_encoder 8 true).run (fun _ => x) 0
    ((out.output_valid.valOf == 1#1) = (x.valOf != 0#8)) ∧
    (x.valOf != 0#8 →
      out.output_unencoded.valOf = (x.valOf &&& (-x.valOf))) := by
  revert hx
  rcases x with ⟨⟨xv, xx⟩⟩
  intro hx
  v05_decide [priority_encoder]

end GoldenCases.PriorityEncoder
