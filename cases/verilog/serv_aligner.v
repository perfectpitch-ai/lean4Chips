/*
 * serv_aligner.v : Realign a misaligned 32-bit word fetched from memory
 *
 * SPDX-FileCopyrightText: 2022 Olof Kindgren <olof@award-winning.me>
 * SPDX-License-Identifier: ISC
 */
module serv_aligner
   (
    input  wire        clk,           // [Clock] Core clock
    input  wire        rst,           // [Input] Synchronous active-high reset
    // Core instruction bus side
    input  wire [31:0] i_ibus_adr,    // [Input] Requested PC address (bit[1]=1 means 16-bit misaligned)
    input  wire        i_ibus_cyc,    // [Input] Core bus cycle valid
    output wire [31:0] o_ibus_rdt,    // [Output] Realigned 32-bit instruction word
    output wire        o_ibus_ack,    // [Output] Realigned instruction ready
    // Wishbone memory bus side
    output wire [31:0] o_wb_ibus_adr, // [Output] Memory fetch address (pc or pc+4)
    output wire        o_wb_ibus_cyc, // [Output] Forwarded memory cycle request
    input  wire [31:0] i_wb_ibus_rdt, // [Input] Raw 32-bit word from memory
    input  wire        i_wb_ibus_ack  // [Input] Memory fetch acknowledge
   );

    // [Comb Wires] Internal reassembled word and ACK gate
    wire [31:0] ibus_rdt_concat;
    wire        ack_en;

    // [State] Upper half-word buffer (unreset FF) and misalignment phase flag (reset FF)
    reg  [15:0] lower_hw;
    reg         ctrl_misal;

    // [Comb] Fetch next aligned word (pc + 4) during second phase of misaligned access
    assign o_wb_ibus_adr = ctrl_misal ? (i_ibus_adr + 32'b100) : i_ibus_adr;
    assign o_wb_ibus_cyc = i_ibus_cyc;

    // [Comb] Gate ACK on first half of misaligned fetch; mux aligned vs concatenated word
    assign o_ibus_ack = i_wb_ibus_ack & ack_en;
    assign o_ibus_rdt = ctrl_misal ? ibus_rdt_concat : i_wb_ibus_rdt;

    // [Seq] Latch upper 16 bits of memory word on every acknowledged fetch
    always @(posedge clk) begin
        if (i_wb_ibus_ack) begin
            lower_hw <= i_wb_ibus_rdt[31:16];
        end
    end

    // [Comb] Concatenate new lower half-word [15:0] with buffered previous upper half-word
    assign ibus_rdt_concat = {i_wb_ibus_rdt[15:0], lower_hw};

    // [Comb] Suppress core ACK during first fetch when address is 16-bit misaligned (adr[1]==1)
    assign ack_en = !(i_ibus_adr[1] & !ctrl_misal);

    // [Seq] Toggle misalignment FSM state across the two-fetch sequence
    always @(posedge clk) begin
        if (rst)
            ctrl_misal <= 0;
        else if (i_wb_ibus_ack & i_ibus_adr[1])
            ctrl_misal <= !ctrl_misal;
    end

endmodule
