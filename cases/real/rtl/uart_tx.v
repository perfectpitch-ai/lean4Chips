/*

Copyright (c) 2014-2017 Alex Forencich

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

`timescale 1ns / 1ps

/*
 * AXI4-Stream UART Transmitter
 */
module uart_tx #
(
    parameter DATA_WIDTH = 8 // [Param] Payload bits per UART frame
)
(
    input  wire                  clk,           // [Clock] System clock
    input  wire                  rst,           // [Input] Synchronous active-high reset

    // AXI4-Stream byte input
    input  wire [DATA_WIDTH-1:0] s_axis_tdata,  // [Input] Transmit payload
    input  wire                  s_axis_tvalid, // [Input] Payload valid
    output wire                  s_axis_tready, // [Output] Transmitter ready handshake

    // Serial line & status
    output wire                  txd,           // [Output] Serial TX line (idle high)
    output wire                  busy,          // [Output] Frame transmission in progress
    input  wire [15:0]           prescale       // [Input] Baud rate divider (bit period = 8 * prescale)
);

// [State] Handshake, serial output, shift buffer (stop bit + payload), prescaler, and bit counter
reg s_axis_tready_reg = 0;
reg txd_reg = 1;
reg busy_reg = 0;
reg [DATA_WIDTH:0] data_reg = 0;
reg [18:0] prescale_reg = 0;
reg [3:0] bit_cnt = 0;

// [Comb Outputs] Direct Moore register outputs
assign s_axis_tready = s_axis_tready_reg;
assign txd = txd_reg;
assign busy = busy_reg;

// [Seq] Single-process TX state machine and baud-rate shift datapath
always @(posedge clk) begin
    if (rst) begin
        s_axis_tready_reg <= 0;
        txd_reg <= 1;       // Idle line state is logic 1
        prescale_reg <= 0;
        bit_cnt <= 0;
        busy_reg <= 0;
    end else begin
        if (prescale_reg > 0) begin
            // Wait out remaining clock ticks of current bit period
            s_axis_tready_reg <= 0;
            prescale_reg <= prescale_reg - 1;
        end else if (bit_cnt == 0) begin
            // Idle state: ready to accept new AXI-Stream byte
            s_axis_tready_reg <= 1;
            busy_reg <= 0;

            if (s_axis_tvalid) begin
                // Latch payload + stop bit (MSB=1) and drive start bit (txd=0)
                s_axis_tready_reg <= !s_axis_tready_reg;
                prescale_reg <= (prescale << 3) - 1;
                bit_cnt <= DATA_WIDTH + 1;
                data_reg <= {1'b1, s_axis_tdata};
                txd_reg <= 0;
                busy_reg <= 1;
            end
        end else begin
            if (bit_cnt > 1) begin
                // Shift out next LSB onto txd via concatenation LHS assignment
                bit_cnt <= bit_cnt - 1;
                prescale_reg <= (prescale << 3) - 1;
                {data_reg, txd_reg} <= {1'b0, data_reg};
            end else if (bit_cnt == 1) begin
                // Drive stop bit (1) for final bit period
                bit_cnt <= bit_cnt - 1;
                prescale_reg <= (prescale << 3);
                txd_reg <= 1;
            end
        end
    end
end

endmodule
