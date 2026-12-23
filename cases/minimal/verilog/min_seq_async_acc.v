// Minimal Verification Case 4 (Sequential — Asynchronous Active-Low Reset):
// Two-stage sample & running accumulator updating 3 registers concurrently via NBA.
`default_nettype none

module min_seq_async_acc (
    input  wire       clk,      // [Clock] Rising-edge clock
    input  wire       rst_n,    // [Input] Asynchronous active-low reset
    input  wire       valid_in, // [Input] Input data valid
    input  wire [7:0] data_in,  // [Input] 8-bit unsigned sample
    output reg  [7:0] sample_q, // [Output] Last accepted input sample
    output reg  [7:0] acc_q,    // [Output] Running sum of accepted samples
    output reg        valid_q   // [Output] Registered valid pulse
);

    // [Seq] Async active-low reset and simultaneous multi-register NBA update
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sample_q <= 8'd0;
            acc_q    <= 8'd0;
            valid_q  <= 1'b0;
        end else begin
            valid_q <= valid_in;
            if (valid_in) begin
                sample_q <= data_in;
                acc_q    <= acc_q + data_in;
            end
        end
    end

endmodule

`resetall
