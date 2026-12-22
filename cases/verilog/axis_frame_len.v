/*

Copyright (c) 2019 Alex Forencich

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.

*/

// Language: Verilog 2001

`resetall
`timescale 1ns / 1ps
`default_nettype none

/*
 * AXI4-Stream frame length measurement
 */
module axis_frame_len #
(
    parameter DATA_WIDTH = 64,                // [Param] AXI stream bus width in bits
    parameter KEEP_ENABLE = (DATA_WIDTH > 8), // [Param] Enable byte-lane tkeep counting
    parameter KEEP_WIDTH = ((DATA_WIDTH+7)/8),// [Param] Number of byte lanes per beat
    parameter LEN_WIDTH = 16                  // [Param] Frame byte/word counter width
)
(
    input  wire                  clk,                 // [Clock] Bus clock
    input  wire                  rst,                 // [Input] Synchronous active-high reset

    // Monitored AXI4-Stream tap
    input  wire [KEEP_WIDTH-1:0] monitor_axis_tkeep,  // [Input] Byte valid mask
    input  wire                  monitor_axis_tvalid, // [Input] Beat valid
    input  wire                  monitor_axis_tready, // [Input] Beat ready
    input  wire                  monitor_axis_tlast,  // [Input] End-of-frame marker

    // Measured length output
    output wire [LEN_WIDTH-1:0]  frame_len,           // [Output] Total words in completed frame
    output wire                  frame_len_valid      // [Output] Single-cycle pulse on frame end
);

// [State & Next-State Comb Vars] Two-process RTL pattern (reg *_reg + comb *_next)
reg [LEN_WIDTH-1:0] frame_len_reg = 0, frame_len_next;
reg frame_len_valid_reg = 1'b0, frame_len_valid_next;

assign frame_len = frame_len_reg;
assign frame_len_valid = frame_len_valid_reg;

// [Comb Loop Vars] Procedural 32-bit signed integers for bounded loop unrolling
integer offset, i, bit_cnt;

// [Comb Process] Next-state combinational logic with sequential blocking assignments
always @* begin
    frame_len_next = frame_len_reg;
    frame_len_valid_next = 1'b0;

    // Clear accumulator on the cycle after reporting previous frame length
    if (frame_len_valid_reg) begin
        frame_len_next = 0;
    end

    if (monitor_axis_tready && monitor_axis_tvalid) begin
        // Assert valid pulse when last beat of frame transfers
        if (monitor_axis_tlast) begin
            frame_len_valid_next = 1'b1;
        end

        // Count active lanes via bounded static for-loop over thermometer masks
        if (KEEP_ENABLE) begin
            bit_cnt = 0;
            for (i = 0; i <= KEEP_WIDTH; i = i + 1) begin
                if (monitor_axis_tkeep == ({KEEP_WIDTH{1'b1}}) >> (KEEP_WIDTH - i))
                    bit_cnt = i;
            end
            frame_len_next = frame_len_next + bit_cnt;
        end else begin
            frame_len_next = frame_len_next + 1;
        end
    end
end

// [Seq Process] Synchronous state update with active-high reset override
always @(posedge clk) begin
    frame_len_reg <= frame_len_next;
    frame_len_valid_reg <= frame_len_valid_next;

    if (rst) begin
        frame_len_reg <= 0;
        frame_len_valid_reg <= 0;
    end
end

endmodule

`resetall
