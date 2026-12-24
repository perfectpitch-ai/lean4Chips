/*
 * serv_alu.v : SERV Arithmetic Logic Unit
 *
 * SPDX-FileCopyrightText: 2018 Olof Kindgren <olof@award-winning.me>
 * SPDX-License-Identifier: ISC
 */
`default_nettype none
module serv_alu
  #(
   parameter W = 1,     // [Param] Bit-serial slice width (1 or 4)
   parameter B = W-1    // [Param] MSB index of slice
  )
  (
   input  wire        clk,       // [Clock] Core clock
   // State / timing control
   input  wire        i_en,      // [Input] Slice enable
   input  wire        i_cnt0,    // [Input] First bit-serial cycle indicator
   output wire        o_cmp,     // [Output] Comparison result bit
   // Operation control
   input  wire        i_sub,     // [Input] 1: subtract/compare, 0: add
   input  wire [1:0]  i_bool_op, // [Input] Boolean op select (00:xor, 01:0, 10:or, 11:and)
   input  wire        i_cmp_eq,  // [Input] 1: equality check, 0: less-than check
   input  wire        i_cmp_sig, // [Input] 1: signed comparison, 0: unsigned
   input  wire [2:0]  i_rd_sel,  // [Input] One-hot output mux mask (bit0:add, bit1:slt, bit2:bool)
   // Data slices
   input  wire [B:0]  i_rs1,     // [Input] Operand A slice
   input  wire [B:0]  i_op_b,    // [Input] Operand B slice
   input  wire [B:0]  i_buf,     // [Input] Pass-through buffer slice (OR-merged into o_rd)
   output wire [B:0]  o_rd       // [Output] Result slice
  );

   // [Comb Wires] Slice arithmetic outputs
   wire [B:0] result_add;
   wire [B:0] result_slt;
   wire       add_cy;

   // [State] Registered comparison accumulator and carry-in vector
   reg        cmp_r;
   reg  [B:0] add_cy_r;

   // [Comb] Sign-bit extraction masked by signed-compare enable
   wire rs1_sx  = i_rs1[B] & i_cmp_sig;
   wire op_b_sx = i_op_b[B] & i_cmp_sig;

   // [Comb] Optional bitwise inversion of operand B for two's-complement subtraction
   wire [B:0] add_b = i_op_b ^ {W{i_sub}};

   // [Comb] (W+1)-bit addition via concatenation LHS destructuring {carry_out, sum}
   assign {add_cy, result_add} = i_rs1 + add_b + add_cy_r;

   // [Comb] 1-bit signed/unsigned less-than and sticky equality evaluation
   wire result_lt = rs1_sx + ~op_b_sx + add_cy;
   wire result_eq = !(|result_add) & (cmp_r | i_cnt0);

   assign o_cmp = i_cmp_eq ? result_eq : result_lt;

   // [Comb] Truth-table muxing for XOR (00), ZERO (01), OR (10), AND (11)
   wire [B:0] result_bool = ((i_rs1 ^ i_op_b) & ~{W{i_bool_op[0]}}) | ({W{i_bool_op[1]}} & i_op_b & i_rs1);

   // [Comb + Generate] Emit SLT bit on LSB at cycle 0; zero-pad upper bits when W > 1
   assign result_slt[0] = cmp_r & i_cnt0;
   generate
      if (W > 1) begin : gen_w_gt_1
         assign result_slt[B:1] = {B{1'b0}};
      end
   endgenerate

   // [Comb] Masked OR-muxing of active datapath results
   assign o_rd = i_buf |
                 ({W{i_rd_sel[0]}} & result_add) |
                 ({W{i_rd_sel[1]}} & result_slt) |
                 ({W{i_rd_sel[2]}} & result_bool);

   // [Seq] Update carry flip-flop (partial bit[0] NBA override) and sticky compare register
   always @(posedge clk) begin
      add_cy_r    <= {W{1'b0}};              // Clear all carry bits by default
      add_cy_r[0] <= i_en ? add_cy : i_sub;  // Override LSB with carry-out or initial sub borrow-in

      if (i_en)
         cmp_r <= o_cmp;
   end

endmodule
