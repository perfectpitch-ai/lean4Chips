// Minimal Verification Case 2 (Pure Combinational):
// Exercises uwire, $clog2, genvar generate-for, procedural integer for-loop, and casez.
`default_nettype none

module min_comb_loop_gen #(
    parameter WIDTH = 4 // [Param] Input vector width (default 4 for 2-bit casez index)
) (
    input  wire  [WIDTH-1:0]       din,       // [Input] Raw 4-bit input vector
    output uwire [WIDTH-1:0]       rev_out,   // [Output] Bit-reversed vector via genvar
    output reg   [$clog2(WIDTH):0] ones_cnt,  // [Output] Set-bit count via integer loop
    output reg   [1:0]             lead_idx,  // [Output] Leading-1 index of rev_out via casez
    output reg                     lead_valid // [Output] 1 when din/rev_out is non-zero
);

    // [Generate] Structural bit reversal using genvar
    genvar g;
    generate
        for (g = 0; g < WIDTH; g = g + 1) begin : gen_rev
            assign rev_out[g] = din[WIDTH - 1 - g];
        end
    endgenerate

    // [Comb Process 1] Popcount accumulation using 32-bit signed integer loop & accumulator
    integer i;
    integer acc;
    always @(*) begin
        acc = 0;
        for (i = 0; i < WIDTH; i = i + 1) begin
            if (din[i])
                acc = acc + 1;
        end
        ones_cnt = acc[$clog2(WIDTH):0];
    end

    // [Comb Process 2] Priority leading-one encoder on rev_out using wildcard casez
    always @(*) begin
        lead_valid = 1'b1;
        casez (rev_out)
            4'b1???: lead_idx = 2'd3;
            4'b01??: lead_idx = 2'd2;
            4'b001?: lead_idx = 2'd1;
            4'b0001: lead_idx = 2'd0;
            default: begin
                lead_valid = 1'b0;
                lead_idx   = 2'd0;
            end
        endcase
    end

endmodule

`resetall
