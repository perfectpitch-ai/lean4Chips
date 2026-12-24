/*

Copyright (c) 2014-2020 Alex Forencich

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

// Language: Verilog-2001

`resetall
`timescale 1ns / 1ps
`default_nettype none

/*
 * Synchronizes an active-high asynchronous reset signal to a given clock by
 * using a pipeline of N registers.
 */
module sync_reset #
(
    // [Param] Depth of synchronizer shift chain (N >= 2)
    parameter N = 2
)
(
    input  wire clk, // [Clock] Sampling clock
    input  wire rst, // [Input] Asynchronous active-high reset
    output wire out  // [Output] Synchronized reset output
);

// [State] N-bit shift register state (vendor attribute preserved as metadata)
(* srl_style = "register" *)
reg [N-1:0] sync_reg = {N{1'b1}};

// [Comb] Drive output from MSB of synchronizer chain
assign out = sync_reg[N-1];

// [Seq] Async-assert, sync-deassert shift pipeline
always @(posedge clk or posedge rst) begin
    if (rst) begin
        sync_reg <= {N{1'b1}};                // Async preset all stages to 1
    end else begin
        sync_reg <= {sync_reg[N-2:0], 1'b0};  // Shift left, feed 0 into LSB
    end
end

endmodule

`resetall
