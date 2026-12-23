// Minimal Verification Case 1 (Pure Combinational):
// Parameterized signed ALU with procedural case block and continuous status flags.
`default_nettype none

module min_comb_alu #(
    parameter WIDTH = 8 // [Param] Datapath bit-width
) (
    input  wire [1:0]              op,        // [Input] 00:add, 01:sub, 10:and, 11:arith_shr1
    input  wire signed [WIDTH-1:0] a,         // [Input] Signed operand A
    input  wire signed [WIDTH-1:0] b,         // [Input] Signed operand B
    output reg  signed [WIDTH-1:0] y,         // [Output] Combinational ALU result
    output wire                    zero_flag, // [Output] 1 when y == 0
    output wire                    lt_signed  // [Output] 1 when signed a < signed b
);

    // [Comb Wires] Precomputed two's-complement sum and difference
    wire signed [WIDTH-1:0] sum  = a + b;
    wire signed [WIDTH-1:0] diff = a - b;

    // [Comb Process] 4-way ALU multiplexer
    always @(*) begin
        case (op)
            2'b00:   y = sum;
            2'b01:   y = diff;
            2'b10:   y = a & b;
            default: y = a >>> 1;
        endcase
    end

    // [Comb Outputs] Continuous flag assignments
    assign zero_flag = (y == {WIDTH{1'b0}});
    assign lt_signed = (a < b);

endmodule

`resetall
