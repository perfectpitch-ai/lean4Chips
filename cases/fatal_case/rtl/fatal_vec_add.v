// Negative Test Case (Fatal Mismatch Demo):
// Intended SPEC : 1-cycle delayed vector sum  `y(t+1) = a(t) + b(t)` (with sync reset to 0).
// Actual RTL    : Deliberately buggy subtraction `y <= a - b`!
module fatal_vec_add #(
    parameter W = 8
) (
    input  wire         clk, // [Clock] Implicit cycle clock
    input  wire         rst, // [Input] Synchronous active-high reset
    input  wire [W-1:0] a,   // [Input] First vector operand
    input  wire [W-1:0] b,   // [Input] Second vector operand
    output reg  [W-1:0] y    // [Output] 1-cycle delayed result (registered)
);
    // [Seq] 1-cycle latency pipeline register with deliberate `-` bug instead of `+`
    always @(posedge clk) begin
        if (rst)
            y <= {W{1'b0}};
        else
            y <= a - b; // [INTENTIONAL BUG] SPEC expects `a + b`!
    end
endmodule
