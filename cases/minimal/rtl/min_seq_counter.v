// Minimal Verification Case 3 (Sequential — Synchronous Reset):
// Parameterized saturating counter with synchronous reset, parallel load, and enable.
`default_nettype none

module min_seq_counter #(
    parameter WIDTH = 4 // [Param] Counter bit-width
) (
    input  wire             clk,      // [Clock] Rising-edge clock
    input  wire             rst,      // [Input] Synchronous active-high reset
    input  wire             en,       // [Input] Count enable
    input  wire             load,     // [Input] Synchronous parallel load
    input  wire [WIDTH-1:0] load_val, // [Input] Parallel load value
    input  wire [WIDTH-1:0] limit,    // [Input] Upper saturation limit
    output reg  [WIDTH-1:0] count,    // [Output] Counter state register
    output wire             at_limit  // [Output] 1 when count >= limit
);

    // [Comb] Unsigned saturation threshold check
    assign at_limit = (count >= limit);

    // [Seq] Synchronous reset, load, and saturating increment
    always @(posedge clk) begin
        if (rst)
            count <= {WIDTH{1'b0}};
        else if (load)
            count <= load_val;
        else if (en) begin
            if (!at_limit)
                count <= count + {{(WIDTH-1){1'b0}}, 1'b1};
            else
                count <= limit;
        end
    end

endmodule

`resetall
