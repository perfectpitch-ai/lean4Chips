/*
 * serv_csr.v : SERV module for handling CSR registers
 *
 * SPDX-FileCopyrightText: 2018 Olof Kindgren <olof@award-winning.me>
 * SPDX-License-Identifier: ISC
 */
`default_nettype none
module serv_csr
  #(
    parameter RESET_STRATEGY = "MINI", // [Param] String parameter ("MINI" vs "NONE")
    parameter W = 1,                   // [Param] Bit-serial slice width (1 or 4)
    parameter B = W-1                  // [Param] Slice MSB index
  )
  (
   input  wire       i_clk,        // [Clock] Core clock
   input  wire       i_rst,        // [Input] Synchronous active-high reset
   // Timing & interrupt triggers
   input  wire       i_trig_irq,   // [Input] Sample timer interrupt edge
   input  wire       i_en,         // [Input] Serial shift enable
   input  wire       i_cnt0to3,    // [Input] Bit window [3:0] active
   input  wire       i_cnt3,       // [Input] Bit 3 strobe (mstatus.MIE position)
   input  wire       i_cnt7,       // [Input] Bit 7 strobe (mie.MTIE position)
   input  wire       i_cnt11,      // [Input] Bit 11 strobe (mstatus.MPP[0])
   input  wire       i_cnt12,      // [Input] Bit 12 strobe (mstatus.MPP[1])
   input  wire       i_cnt_done,   // [Input] Final bit 31 strobe
   input  wire       i_mem_op,     // [Input] Memory load/store instruction
   input  wire       i_mtip,       // [Input] External machine timer interrupt pin
   input  wire       i_trap,       // [Input] Trap entry active
   output reg        o_new_irq,    // [Output] Registered rising-edge IRQ pending flag
   // CSR operation decode
   input  wire       i_e_op,       // [Input] ECALL / EBREAK op
   input  wire       i_ebreak,     // [Input] Distinguish EBREAK (1) from ECALL (0)
   input  wire       i_mem_cmd,    // [Input] Store (1) vs Load (0) for mcause encoding
   input  wire       i_mstatus_en, // [Input] Select mstatus CSR
   input  wire       i_mie_en,     // [Input] Select mie CSR
   input  wire       i_mcause_en,  // [Input] Select mcause CSR
   input  wire [1:0] i_csr_source, // [Input] CSR ALU mode (CSR/EXT/SET/CLR)
   input  wire       i_mret,       // [Input] MRET trap return
   input  wire       i_csr_d_sel,  // [Input] 1: immediate operand, 0: rs1 operand
   // Serial CSR datapath
   input  wire [B:0] i_rf_csr_out, // [Input] RAM-backed CSR slice (mscratch/mtvec/mepc)
   output wire [B:0] o_csr_in,     // [Output] Updated CSR slice written back to RF
   input  wire [B:0] i_csr_imm,    // [Input] Zero-extended CSR immediate slice
   input  wire [B:0] i_rs1,        // [Input] rs1 source slice
   output wire [B:0] o_q           // [Output] Old CSR value slice to rd
  );

   // [Enum Constants] CSR write-update modes
   localparam [1:0]
     CSR_SOURCE_CSR = 2'b00,
     CSR_SOURCE_EXT = 2'b01,
     CSR_SOURCE_SET = 2'b10,
     CSR_SOURCE_CLR = 2'b11;

   // [State] Architectural CSR status bits and timer IRQ edge detector
   reg       mstatus_mie;
   reg       mstatus_mpie;
   reg       mie_mtie;
   reg       mcause31;
   reg [3:0] mcause3_0;
   reg       timer_irq_r;

   // [Comb Wires] Internal serial CSR datapath signals
   wire [B:0] mcause;
   wire [B:0] csr_in;
   wire [B:0] csr_out;
   wire [B:0] mstatus;

   // [Comb] Select CSR source operand (immediate vs rs1)
   wire [B:0] d = i_csr_d_sel ? i_csr_imm : i_rs1;

   // [Comb + 4-State 'bx] CSR read-modify-write mux with explicit 1'bx unreachable fallback
   assign csr_in = (i_csr_source == CSR_SOURCE_EXT) ? d :
                   (i_csr_source == CSR_SOURCE_SET) ? csr_out | d :
                   (i_csr_source == CSR_SOURCE_CLR) ? csr_out & ~d :
                   (i_csr_source == CSR_SOURCE_CSR) ? csr_out :
                   {W{1'bx}};

   // [Generate] Width-dependent serial projection of mstatus (MIE at bit 3, MPP=11 at bits 12:11)
   generate
      if (W == 1) begin : gen_mstatus_w1
         assign mstatus = ((mstatus_mie & i_cnt3) | (i_cnt11 | i_cnt12));
      end else if (W == 4) begin : gen_mstatus_w4
         assign mstatus = {i_cnt11 | (mstatus_mie & i_cnt3), 2'b00, i_cnt12};
      end
   endgenerate

   // [Comb] Combine selected CSR readback slices
   assign csr_out = ({W{i_mstatus_en & i_en}} & mstatus) |
                    i_rf_csr_out |
                    ({W{i_mcause_en & i_en}} & mcause);

   assign o_q = csr_out;

   wire timer_irq = i_mtip & mstatus_mie & mie_mtie;

   // [Comb] Serialize mcause[3:0] in low window and interrupt flag mcause[31] on final cycle
   assign mcause = i_cnt0to3  ? mcause3_0[B:0] :
                   i_cnt_done ? {mcause31, {B{1'b0}}} :
                                {W{1'b0}};

   assign o_csr_in = csr_in;

   // [Seq] Update CSR registers, trap stack (MIE/MPIE), mcause shift/encode, and optional reset
   always @(posedge i_clk) begin
      if (i_trig_irq) begin
         timer_irq_r <= timer_irq;
         o_new_irq   <= timer_irq & !timer_irq_r;
      end

      if (i_mie_en & i_cnt7)
         mie_mtie <= csr_in[B];

      // Update mstatus.MIE on trap entry (clear), MRET (restore MPIE), or CSR write
      if ((i_trap & i_cnt_done) | i_mstatus_en & i_cnt3 & i_en | i_mret)
         mstatus_mie <= !i_trap & (i_mret ? mstatus_mpie : csr_in[B]);

      // Save old MIE into MPIE upon trap entry
      if (i_trap & i_cnt_done)
         mstatus_mpie <= mstatus_mie;

      // Shift or trap-encode mcause[3:0] (7:timer, 3/11:ebreak/ecall, 4/6:load/store, 0:jump)
      if (i_mcause_en & i_en & i_cnt0to3 | (i_trap & i_cnt_done)) begin
         mcause3_0[3] <= (i_e_op & !i_ebreak) | (!i_trap & csr_in[B]);
         mcause3_0[2] <= o_new_irq | i_mem_op | (!i_trap & ((W == 1) ? mcause3_0[3] : csr_in[(W == 1) ? 0 : 2]));
         mcause3_0[1] <= o_new_irq | i_e_op | (i_mem_op & i_mem_cmd) | (!i_trap & ((W == 1) ? mcause3_0[2] : csr_in[(W == 1) ? 0 : 1]));
         mcause3_0[0] <= o_new_irq | i_e_op | (!i_trap & ((W == 1) ? mcause3_0[1] : csr_in[0]));
      end

      if (i_mcause_en & i_cnt_done | i_trap)
         mcause31 <= i_trap ? o_new_irq : csr_in[B];

      // Conditional reset gated by string parameter RESET_STRATEGY
      if (i_rst)
         if (RESET_STRATEGY != "NONE") begin
            o_new_irq <= 1'b0;
            mie_mtie  <= 1'b0;
         end
   end

endmodule
