// Minimal Verification Case 5 (Module Nesting / Hierarchy — Phase 4):
// Two-module single-file hierarchical MAC (parent `min_hier_mac` instantiates child `min_child_scaled_add`
// with port width adaptation from 8-bit child input to 12-bit parent accumulator).
`default_nettype none

module min_child_scaled_add (
    input  wire        scale_x2, // [Input] 1: shift sample left by 1, 0: x1
    input  wire [7:0]  sample,   // [Input] 8-bit unsigned sample
    output wire [8:0]  scaled    // [Output] 9-bit scaled result (no overflow)
);
    // [Comb] Shift-or-pass into 9-bit unsigned output
    assign scaled = scale_x2 ? {sample, 1'b0} : {1'b0, sample};
endmodule

module min_hier_mac (
    input  wire        clk,      // [Clock] System clock
    input  wire        rst,      // [Input] Synchronous active-high reset
    input  wire        en,       // [Input] Accumulate enable
    input  wire        scale_x2, // [Input] Forwarded to child scaler
    input  wire [7:0]  sample,   // [Input] 8-bit input sample
    output wire [8:0]  cur_step, // [Output] Combinational tap from child output
    output reg  [11:0] acc       // [Output] 12-bit registered accumulator
);
    // [Comb Wire] Interconnect driven by child module output
    wire [8:0] child_out;

    // [Submodule Instantiation] Child pure-combinational scaler
    min_child_scaled_add u_scaler (
        .scale_x2(scale_x2),
        .sample(sample),
        .scaled(child_out)
    );

    assign cur_step = child_out;

    // [Seq] Accumulate zero-extended 9-bit child output into 12-bit register
    always @(posedge clk) begin
        if (rst)
            acc <= 12'd0;
        else if (en)
            acc <= acc + {3'b000, child_out};
    end
endmodule

`resetall
