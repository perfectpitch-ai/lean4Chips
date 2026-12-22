/*
 * serv_bufreg.v : SERV buffer register for load/store address and shift data
 *
 * SPDX-FileCopyrightText: 2019 Olof Kindgren <olof@award-winning.me>
 * SPDX-License-Identifier: ISC
 */
module serv_bufreg #(
      parameter [0:0] MDU = 0, // [Param] Enable MDU alignment masking
      parameter W = 1,         // [Param] Slice bit-width (1 or 4)
      parameter B = W-1        // [Param] Slice MSB index
)(
   input  wire        i_clk,            // [Clock] Core clock
   // Timing / phase strobes
   input  wire        i_cnt0,           // [Input] Cycle 0 strobe
   input  wire        i_cnt1,           // [Input] Cycle 1 strobe
   input  wire        i_cnt_done,       // [Input] Last cycle strobe
   input  wire        i_en,             // [Input] Shift enable
   input  wire        i_init,           // [Input] Initialization phase flag
   input  wire        i_mdu_op,         // [Input] Active MDU operation flag
   output wire [1:0]  o_lsb,            // [Output] Lowest 2 address bits for byte lane alignment
   // Datapath control
   input  wire        i_rs1_en,         // [Input] Gate rs1 into serial adder
   input  wire        i_imm_en,         // [Input] Gate immediate into serial adder
   input  wire        i_clr_lsb,        // [Input] Force LSB of immediate to 0 (e.g. JALR)
   input  wire        i_shift_op,       // [Input] Shift operation active (W==4 mode)
   input  wire        i_right_shift_op, // [Input] Right shift select (W==4 mode)
   input  wire [2:0]  i_shamt,          // [Input] Sub-word shift amount
   input  wire        i_sh_signed,      // [Input] Arithmetic sign-fill enable
   // Serial data slices & parallel word outputs
   input  wire [B:0]  i_rs1,            // [Input] rs1 slice
   input  wire [B:0]  i_imm,            // [Input] Immediate slice
   output wire [B:0]  o_q,              // [Output] Serial data output slice
   output wire [31:0] o_dbus_adr,       // [Output] Word-aligned 32-bit data bus address
   output wire [31:0] o_ext_rs1         // [Output] Parallel 32-bit shift register snapshot
);

   // [Comb & State] Serial address adder signals, carry register, and 32-bit shift buffer
   wire       c;
   wire [B:0] q;
   reg  [B:0] c_r;
   reg [31:0] data;
   wire [B:0] clr_lsb;

   // [Comb + Generate] Mask bit 0 of immediate on cycle 0 when i_clr_lsb is set
   assign clr_lsb[0] = i_cnt0 & i_clr_lsb;
   generate
      if (W > 1) begin : gen_clr_lsb_w_gt_1
         assign clr_lsb[B:1] = {B{1'b0}};
      end
   endgenerate

   // [Comb] Serial adder with carry-out destructuring {c, q}
   assign {c, q} = {1'b0, (i_rs1 & {W{i_rs1_en}})} + {1'b0, (i_imm & {W{i_imm_en}} & ~clr_lsb)} + c_r;

   // [Seq] Register carry-out into bit 0 for next slice cycle
   always @(posedge i_clk) begin
      c_r    <= {W{1'b0}};
      c_r[0] <= c & i_en;
   end

   // [Generate] Width-specialized shift register update and output tap selection
   generate
      if (W == 1) begin : gen_w_eq_1
         // [Seq] 1-bit serial right-shift with split upper [31:2] and lower [1:0] enables
         always @(posedge i_clk) begin
            if (i_en)
               data[31:2] <= {i_init ? q : {W{data[31] & i_sh_signed}}, data[31:3]};

            if (i_init ? (i_cnt0 | i_cnt1) : i_en)
               data[1:0] <= {i_init ? q : data[2], data[1]};
         end
         assign o_lsb = (MDU & i_mdu_op) ? 2'b00 : data[1:0];
         assign o_q   = data[0] & {W{i_en}};
      end else if (W == 4) begin : gen_lsb_w_4
         // [Local State] Scoped registers inside W==4 generate branch
         reg [1:0]   lsb;
         reg [W-2:0] data_tail;

         // [Comb] Compute barrel tap offset for 4-bit slice shifts
         wire [2:0] shift_amount =
            !i_shift_op      ? 3'd3 :
            i_right_shift_op ? (3'd3 + {1'b0, i_shamt[1:0]}) :
                               ({1'b0, ~i_shamt[1:0]});

         // [Seq] Shift 32-bit buffer by W=4 bits per cycle and save tail bits
         always @(posedge i_clk) begin
            if (i_en)
               if (i_cnt0) lsb <= q[1:0];
            if (i_en)
               data <= {i_init ? q : {W{i_sh_signed & data[31]}}, data[31:W]};
            if (i_en)
               data_tail <= data[B:1] & {B{~i_cnt_done}};
         end

         // [Comb] Variable indexed part-select (+:) for sub-nibble shift alignment
         wire [2*W+B-2:0] muxdata = {data[W+B-1:0], data_tail};
         wire [B:0]       muxout  = muxdata[{1'b0, shift_amount} +: W];

         assign o_lsb = (MDU & i_mdu_op) ? 2'b00 : lsb;
         assign o_q   = i_en ? muxout : {W{1'b0}};
      end
   endgenerate

   // [Comb Outputs] Expose word-aligned address (2 LSBs zeroed) and full shift register
   assign o_dbus_adr = {data[31:2], 2'b00};
   assign o_ext_rs1  = data;

endmodule
