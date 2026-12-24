/-
  ModuleCases.PriorityEncoder
  按 `Module → Logic → Signal → Basic` 全框架自顶向下构建的 RTL 模型 4：
  对照 `cases/real/rtl/priority_encoder.v`。

  自顶向下调用链核验：
  - 顶层：`def priority_encoder (WIDTH : parameter := 4) (LSB_HIGH_PRIORITY : parameter Bool := false) : Module ...`；
  - 端口层：输入 `input_unencoded : wire WIDTH`，输出 `output_valid : wire 1`、`output_encoded : wire (clog2 WIDTH)`、`output_unencoded : wire WIDTH`；
  - 内部信号与逻辑层：
    • `input_padded : wire W` 由 `assign` 零扩展驱动；
    • `stage_valid` 与 `stage_enc` 是**真正存放 `wire HALF_W` 信号的二维解包线网数组** `UnpackedArray LEVELS (wire HALF_W)`！
    • 每一层 `generateFold`（`genvar`）与 `generateIf` 内部均通过第 3 层 `assign` 构造新的 `wire` 信号节点！
-/
import Verilog05.Prelude

open Verilog05

namespace ModuleCases.PriorityEncoder

/-! ### 1. 派生参数与原名信号级端口定义 -/

@[simp] def peLevels (WIDTH : parameter) : localparam :=
  if WIDTH > 2 then clog2 WIDTH else 1

@[simp] def pePaddedW (WIDTH : parameter) : localparam :=
  vpow 2 (peLevels WIDTH)

structure PriorityEncoderIn (WIDTH : parameter := 4) where
  input_unencoded : wire WIDTH

structure PriorityEncoderOut (WIDTH : parameter := 4) where
  output_valid     : wire 1
  output_encoded   : wire (clog2 WIDTH)
  output_unencoded : wire WIDTH

/-! ### 2. 以 `Module` + 二维 `wire` 数组 + `assign` 自顶向下实现的 `priority_encoder` -/

def priority_encoder (WIDTH : parameter := 4) (LSB_HIGH_PRIORITY : parameter Bool := false) :
    Module (PriorityEncoderIn WIDTH) (PriorityEncoderOut WIDTH) :=
  let LEVELS : localparam := peLevels WIDTH
  let W      : localparam := pePaddedW WIDTH
  let HALF_W : localparam := W / 2
  Module.mk fun inp =>
    -- 对照: wire [W-1:0] input_padded = {{W-WIDTH{1'b0}}, input_unencoded};
    let input_padded : wire W := assign inp.input_unencoded W .unsigned

    -- 对照: wire [W/2-1:0] stage_valid[LEVELS-1:0];
    --       wire [W/2-1:0] stage_enc[LEVELS-1:0];
    -- 注意：数组元素本身就是第 2 层的 `wire HALF_W` 信号！
    let zero_wire : wire HALF_W := Signal.const 0
    let init_arr  : UnpackedArray LEVELS (wire HALF_W) := UnpackedArray.init zero_wire

    -- Stage 0: 对照 `for (n = 0; n < W/2; n = n + 1) begin : loop_in`
    let (sv0, se0) :=
      generateFold HALF_W (zero_wire, zero_wire)
        (fun (n : genvar) (acc : wire HALF_W × wire HALF_W) =>
          let nNat := n.toNat
          let next_v : wire HALF_W :=
            assign fun t =>
              let v_bit : VVal .unsigned 1 := |ᵥ ((input_padded t)⟦nNat * 2 + 1 : nNat * 2⟧)
              VVal.updateBit nNat (acc.1 t) v_bit
          let next_e : wire HALF_W :=
            assign fun t =>
              let e_bit : VVal .unsigned 1 :=
                generateIf LSB_HIGH_PRIORITY
                  (!ᵥ ((input_padded t)⟦nNat * 2⟧))
                  ((input_padded t)⟦nNat * 2 + 1⟧)
              VVal.updateBit nNat (acc.2 t) e_bit
          (next_v, next_e))

    let stage_valid_0 := init_arr.setAt 0 sv0
    let stage_enc_0   := init_arr.setAt 0 se0

    -- Stages 1 .. LEVELS-1: 对照 `for (l = 1; l < LEVELS; l = l + 1)`
    let (stage_valid, stage_enc) :=
      generateFold (LEVELS - 1) (stage_valid_0, stage_enc_0)
        (fun (l : genvar) (arrs : UnpackedArray LEVELS (wire HALF_W) ×
                                  UnpackedArray LEVELS (wire HALF_W)) =>
          let lNat  := l.toNat
          let prevV : wire HALF_W := arrs.1.getAt (lNat - 1)
          let prevE : wire HALF_W := arrs.2.getAt (lNat - 1)
          let nodes := W / (2 * vpow 2 lNat)
          let (svL, seL) :=
            generateFold nodes (zero_wire, zero_wire)
              (fun (n : genvar) (cur : wire HALF_W × wire HALF_W) =>
                let nNat := n.toNat
                let next_v : wire HALF_W :=
                  assign fun t =>
                    let v_bit : VVal .unsigned 1 := |ᵥ ((prevV t)⟦nNat * 2 + 1 : nNat * 2⟧)
                    VVal.updateBit nNat (cur.1 t) v_bit
                let next_e : wire HALF_W :=
                  assign fun t =>
                    let lo_enc : VVal .unsigned lNat := VVal.slice ((nNat * 2) * lNat) lNat (prevE t)
                    let hi_enc : VVal .unsigned lNat := VVal.slice ((nNat * 2 + 1) * lNat) lNat (prevE t)
                    let merged_enc : VVal .unsigned (1 + lNat) :=
                      generateIf LSB_HIGH_PRIORITY
                        (((prevV t)⟦nNat * 2⟧) ?ᵥ ((0 : VVal .unsigned 1) ++ lo_enc) : ((1 : VVal .unsigned 1) ++ hi_enc))
                        (((prevV t)⟦nNat * 2 + 1⟧) ?ᵥ ((1 : VVal .unsigned 1) ++ hi_enc) : ((0 : VVal .unsigned 1) ++ lo_enc))
                    VVal.updateSlice (nNat * (1 + lNat)) (1 + lNat) (cur.2 t) merged_enc
                (next_v, next_e))
          (arrs.1.setAt lNat svL, arrs.2.setAt lNat seL))
        1

    -- 对照三条顶层输出 `assign`：
    let rootV : wire HALF_W := stage_valid.getAt (LEVELS - 1)
    let rootE : wire HALF_W := stage_enc.getAt   (LEVELS - 1)

    let output_valid : wire 1 :=
      assign (fun t => (rootV t)⟦0⟧)
    let output_encoded : wire (clog2 WIDTH) :=
      assign (fun t => VVal.slice 0 (clog2 WIDTH) (rootE t))
    let output_unencoded : wire WIDTH :=
      assign (fun t => (1 : VVal .unsigned WIDTH) <<ᵥ (output_encoded t))

    { output_valid, output_encoded, output_unencoded }

/-! ### 3. 基于 `Module` 实例的任意周期信号级规格证明（零 `sorry`） -/

/-- 单拍纯值级树归约等价求值核（供 `v05_decide` 对信号级二维数组当拍切片直接做位爆破归约）。 -/
def peCombEval (WIDTH : parameter := 4) (LSB_HIGH_PRIORITY : parameter Bool := false)
    (input_unencoded : VVal .unsigned WIDTH) :
    VVal .unsigned 1 × VVal .unsigned (clog2 WIDTH) × VVal .unsigned WIDTH :=
  let LEVELS : localparam := peLevels WIDTH
  let W      : localparam := pePaddedW WIDTH
  let HALF_W : localparam := W / 2
  let input_padded : VVal .unsigned W := VVal.assignTo W .unsigned input_unencoded
  let init_arr : UnpackedArray LEVELS (VVal .unsigned HALF_W) := UnpackedArray.init 0
  let (sv0, se0) :=
    generateFold HALF_W ((0 : VVal .unsigned HALF_W), (0 : VVal .unsigned HALF_W))
      (fun (n : genvar) (acc : VVal .unsigned HALF_W × VVal .unsigned HALF_W) =>
        let nNat := n.toNat
        let v_bit : VVal .unsigned 1 := |ᵥ (input_padded⟦nNat * 2 + 1 : nNat * 2⟧)
        let e_bit : VVal .unsigned 1 :=
          generateIf LSB_HIGH_PRIORITY (!ᵥ (input_padded⟦nNat * 2⟧)) (input_padded⟦nNat * 2 + 1⟧)
        (VVal.updateBit nNat acc.1 v_bit, VVal.updateBit nNat acc.2 e_bit))
  let stage_valid_0 := init_arr.setAt 0 sv0
  let stage_enc_0   := init_arr.setAt 0 se0
  let (stage_valid, stage_enc) :=
    generateFold (LEVELS - 1) (stage_valid_0, stage_enc_0)
      (fun (l : genvar) (arrs : UnpackedArray LEVELS (VVal .unsigned HALF_W) ×
                                UnpackedArray LEVELS (VVal .unsigned HALF_W)) =>
        let lNat  := l.toNat
        let prevV := arrs.1.getAt (lNat - 1)
        let prevE := arrs.2.getAt (lNat - 1)
        let nodes := W / (2 * vpow 2 lNat)
        let (svL, seL) :=
          generateFold nodes ((0 : VVal .unsigned HALF_W), (0 : VVal .unsigned HALF_W))
            (fun (n : genvar) (cur : VVal .unsigned HALF_W × VVal .unsigned HALF_W) =>
              let nNat := n.toNat
              let v_bit : VVal .unsigned 1 := |ᵥ (prevV⟦nNat * 2 + 1 : nNat * 2⟧)
              let lo_enc : VVal .unsigned lNat := VVal.slice ((nNat * 2) * lNat) lNat prevE
              let hi_enc : VVal .unsigned lNat := VVal.slice ((nNat * 2 + 1) * lNat) lNat prevE
              let merged_enc : VVal .unsigned (1 + lNat) :=
                generateIf LSB_HIGH_PRIORITY
                  ((prevV⟦nNat * 2⟧) ?ᵥ ((0 : VVal .unsigned 1) ++ lo_enc) : ((1 : VVal .unsigned 1) ++ hi_enc))
                  ((prevV⟦nNat * 2 + 1⟧) ?ᵥ ((1 : VVal .unsigned 1) ++ hi_enc) : ((0 : VVal .unsigned 1) ++ lo_enc))
              (VVal.updateBit nNat cur.1 v_bit,
               VVal.updateSlice (nNat * (1 + lNat)) (1 + lNat) cur.2 merged_enc))
        (arrs.1.setAt lNat svL, arrs.2.setAt lNat seL))
      1
  let out_valid : VVal .unsigned 1 := (stage_valid.getAt (LEVELS - 1))⟦0⟧
  let out_enc   : VVal .unsigned (clog2 WIDTH) := VVal.slice 0 (clog2 WIDTH) (stage_enc.getAt (LEVELS - 1))
  let out_unenc : VVal .unsigned WIDTH := (1 : VVal .unsigned WIDTH) <<ᵥ out_enc
  (out_valid, out_enc, out_unenc)

theorem priority_encoder_w8_at_cycle (lsbPrio : Bool) (sig : wire 8) (t : Nat) :
    let u := (priority_encoder 8 lsbPrio).inst { input_unencoded := sig }
    let g := peCombEval 8 lsbPrio (sig t)
    u.output_valid t     = g.1 ∧
    u.output_encoded t   = g.2.1 ∧
    u.output_unencoded t = g.2.2 := by
  cases lsbPrio <;> exact ⟨rfl, rfl, rfl⟩

/-- 定理 1（`WIDTH = 8, LSB_HIGH_PRIORITY = false` 3 层二叉树 MSB 最高优先级信号级规格）：
    例化 `priority_encoder 8 false` 后，在任意周期 `t` 对任意二值输入线网 `inp.input_unencoded t` 严格满足最高有效位独热与编码规格！ -/
theorem priority_encoder_mod_w8_msb_spec (inp : PriorityEncoderIn 8) (t : Nat)
    (hx : (inp.input_unencoded t).isTwoState = true) :
    let u := Module.instantiate "u_pe8_msb" (priority_encoder 8 false) inp
    (((u.output_valid t).valOf == 1#1) = ((inp.input_unencoded t).valOf != 0#8)) ∧
    ((inp.input_unencoded t).valOf != 0#8 →
      (u.output_unencoded t).valOf = (1#8 <<< (u.output_encoded t).valOf) ∧
      ((inp.input_unencoded t).valOf &&& (u.output_unencoded t).valOf) = (u.output_unencoded t).valOf ∧
      ((inp.input_unencoded t).valOf - (u.output_unencoded t).valOf).ult (u.output_unencoded t).valOf = true) := by
  rcases inp with ⟨sig⟩
  dsimp only [Module.instantiate] at hx ⊢
  have ⟨hv, he, hu⟩ := priority_encoder_w8_at_cycle false sig t
  rw [hv, he, hu]
  revert hx
  generalize sig t = x
  rcases x with ⟨⟨xv, xx⟩⟩
  intro hx
  v05_decide [peCombEval]

/-- 定理 2（`WIDTH = 8, LSB_HIGH_PRIORITY = true` 3 层二叉树 LSB 最高优先级信号级规格）：
    例化 `priority_encoder 8 true` 后，在任意周期 `t` 对非零 8-bit 输入精确输出最低有效 `1` 位独热掩码 `x & (-x)`！ -/
theorem priority_encoder_mod_w8_lsb_spec (inp : PriorityEncoderIn 8) (t : Nat)
    (hx : (inp.input_unencoded t).isTwoState = true) :
    let u := Module.instantiate "u_pe8_lsb" (priority_encoder 8 true) inp
    (((u.output_valid t).valOf == 1#1) = ((inp.input_unencoded t).valOf != 0#8)) ∧
    ((inp.input_unencoded t).valOf != 0#8 →
      (u.output_unencoded t).valOf = ((inp.input_unencoded t).valOf &&& (-(inp.input_unencoded t).valOf))) := by
  rcases inp with ⟨sig⟩
  dsimp only [Module.instantiate] at hx ⊢
  have ⟨hv, _, hu⟩ := priority_encoder_w8_at_cycle true sig t
  rw [hv, hu]
  revert hx
  generalize sig t = x
  rcases x with ⟨⟨xv, xx⟩⟩
  intro hx
  v05_decide [peCombEval]

end ModuleCases.PriorityEncoder
