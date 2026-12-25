/-
  PriorityEncoder_Rtl
  [Step 2: 翻译器自动生成 - 纯硬件实现层]
  对照 `cases/real/rtl/priority_encoder.v`：纯组合树形参数化优先级编码器。
-/
import PriorityEncoder_Ports

open Verilog05

namespace PriorityEncoder

@[simp] def peLevels (WIDTH : parameter) : localparam :=
  if WIDTH > 2 then clog2 WIDTH else 1

@[simp] def pePaddedW (WIDTH : parameter) : localparam :=
  vpow 2 (peLevels WIDTH)

def rtl (p : Params := {}) : Module (InputPorts p) (OutputPorts p) :=
  let LEVELS : localparam := peLevels p.WIDTH
  let W      : localparam := pePaddedW p.WIDTH
  let HALF_W : localparam := W / 2
  Module.mk fun inp =>
    let input_padded : wire W := assign inp.input_unencoded W .unsigned
    let zero_wire : wire HALF_W := Signal.const 0
    let init_arr  : UnpackedArray LEVELS (wire HALF_W) := UnpackedArray.init zero_wire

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
                generateIf p.LSB_HIGH_PRIORITY
                  (!ᵥ ((input_padded t)⟦nNat * 2⟧))
                  ((input_padded t)⟦nNat * 2 + 1⟧)
              VVal.updateBit nNat (acc.2 t) e_bit
          (next_v, next_e))

    let stage_valid_0 := init_arr.setAt 0 sv0
    let stage_enc_0   := init_arr.setAt 0 se0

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
                      generateIf p.LSB_HIGH_PRIORITY
                        (((prevV t)⟦nNat * 2⟧) ?ᵥ ((0 : VVal .unsigned 1) ++ lo_enc) : ((1 : VVal .unsigned 1) ++ hi_enc))
                        (((prevV t)⟦nNat * 2 + 1⟧) ?ᵥ ((1 : VVal .unsigned 1) ++ hi_enc) : ((0 : VVal .unsigned 1) ++ lo_enc))
                    VVal.updateSlice (nNat * (1 + lNat)) (1 + lNat) (cur.2 t) merged_enc
                (next_v, next_e))
          (arrs.1.setAt lNat svL, arrs.2.setAt lNat seL))
        1

    let rootV : wire HALF_W := stage_valid.getAt (LEVELS - 1)
    let rootE : wire HALF_W := stage_enc.getAt   (LEVELS - 1)

    let output_valid : wire 1 :=
      assign (fun t => (rootV t)⟦0⟧)
    let output_encoded : wire (clog2 p.WIDTH) :=
      assign (fun t => VVal.slice 0 (clog2 p.WIDTH) (rootE t))
    let output_unencoded : wire p.WIDTH :=
      assign (fun t => (1 : VVal .unsigned p.WIDTH) <<ᵥ (output_encoded t))

    { output_valid, output_encoded, output_unencoded }

end PriorityEncoder
