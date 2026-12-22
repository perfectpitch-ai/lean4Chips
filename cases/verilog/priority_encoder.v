/*

Copyright (c) 2014-2021 Alex Forencich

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
 * Priority encoder module (pure combinational binary reduction tree)
 */
module priority_encoder #
(
    parameter WIDTH = 4,             // [Param] Input bit-vector width
    parameter LSB_HIGH_PRIORITY = 0  // [Param] 0: MSB has highest priority, 1: LSB has highest priority
)
(
    input  wire [WIDTH-1:0]         input_unencoded,  // [Input] Raw request bitmap
    output wire                     output_valid,     // [Output] 1 if any input bit is asserted
    output wire [$clog2(WIDTH)-1:0] output_encoded,   // [Output] Binary index of winning bit
    output wire [WIDTH-1:0]         output_unencoded  // [Output] One-hot mask of winning bit
);

// [Derived Params] Tree depth via $clog2 and power-of-two padded width
parameter LEVELS = WIDTH > 2 ? $clog2(WIDTH) : 1;
parameter W = 2**LEVELS;

// [Comb] Zero-pad input to power-of-two width W
wire [W-1:0] input_padded = {{W-WIDTH{1'b0}}, input_unencoded};

// [Comb 2D Net Arrays] Per-level valid flags and packed encoded indices
wire [W/2-1:0] stage_valid[LEVELS-1:0];
wire [W/2-1:0] stage_enc[LEVELS-1:0];

// [Generate Tree] Balanced binary reduction across LEVELS stages
generate
    genvar l, n;

    // Stage 0: pairwise leaf reduction of adjacent input bits
    for (n = 0; n < W/2; n = n + 1) begin : loop_in
        assign stage_valid[0][n] = |input_padded[n*2+1:n*2];
        if (LSB_HIGH_PRIORITY) begin
            assign stage_enc[0][n] = !input_padded[n*2+0]; // Bit 0 wins over bit 1
        end else begin
            assign stage_enc[0][n] = input_padded[n*2+1];  // Bit 1 wins over bit 0
        end
    end

    // Stages 1 .. LEVELS-1: merge pairs of sub-trees and prepend MSB of winning half
    for (l = 1; l < LEVELS; l = l + 1) begin : loop_levels
        for (n = 0; n < W/(2*2**l); n = n + 1) begin : loop_compress
            assign stage_valid[l][n] = |stage_valid[l-1][n*2+1:n*2];
            if (LSB_HIGH_PRIORITY) begin
                assign stage_enc[l][(n+1)*(l+1)-1:n*(l+1)] =
                    stage_valid[l-1][n*2+0]
                        ? {1'b0, stage_enc[l-1][(n*2+1)*l-1:(n*2+0)*l]}
                        : {1'b1, stage_enc[l-1][(n*2+2)*l-1:(n*2+1)*l]};
            end else begin
                assign stage_enc[l][(n+1)*(l+1)-1:n*(l+1)] =
                    stage_valid[l-1][n*2+1]
                        ? {1'b1, stage_enc[l-1][(n*2+2)*l-1:(n*2+1)*l]}
                        : {1'b0, stage_enc[l-1][(n*2+1)*l-1:(n*2+0)*l]};
            end
        end
    end
endgenerate

// [Comb Outputs] Extract root valid/index and decode one-hot output via dynamic left shift
assign output_valid = stage_valid[LEVELS-1];
assign output_encoded = stage_enc[LEVELS-1];
assign output_unencoded = 1 << output_encoded;

endmodule

`resetall
