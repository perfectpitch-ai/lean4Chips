// Minimal Verification Case 7 (Hierarchical Module Nesting — Dual Submodule Instantiation):
// Child `min_clamp_unit` clamps an unsigned input to `hi_lim` and asserts `clamped`.
// Parent `min_nest_clamp_acc` instantiates two `min_clamp_unit` blocks (`u_clamp_a`, `u_clamp_b`),
// outputs combinational `any_clamped`, and registers the zero-extended sum `sum_q` on `posedge clk`.
`default_nettype none

module min_clamp_unit #(
    parameter WIDTH = 8
) (
    input  wire [WIDTH-1:0] din,     // [Input] Raw unsigned data
    input  wire [WIDTH-1:0] hi_lim,  // [Input] Unsigned upper clamp threshold
    output wire [WIDTH-1:0] dout,    // [Output] Clamped unsigned data
    output wire             clamped  // [Output] 1 when din strictly exceeds hi_lim
);
    // [Comb] Detect strictly-above-threshold condition
    assign clamped = (din > hi_lim);

    // [Comb] Saturate dout to hi_lim when clamped, else pass din through
    assign dout = clamped ? hi_lim : din;
endmodule

module min_nest_clamp_acc #(
    parameter WIDTH = 8
) (
    input  wire             clk,         // [Clock] Rising-edge system clock
    input  wire             rst,         // [Input] Synchronous active-high reset
    input  wire             en,          // [Input] Register update enable
    input  wire [WIDTH-1:0] a,           // [Input] Channel A unsigned operand
    input  wire [WIDTH-1:0] b,           // [Input] Channel B unsigned operand
    input  wire [WIDTH-1:0] hi_lim,      // [Input] Shared upper clamp threshold
    output wire             any_clamped, // [Output] Combinational OR of child clamp flags
    output reg  [WIDTH:0]   sum_q        // [Output] Registered (WIDTH+1)-bit sum of clamped a and b
);
    // [Comb Wires] Internal interconnects driven by the two child instances
    wire [WIDTH-1:0] ca;
    wire [WIDTH-1:0] cb;
    wire             flag_a;
    wire             flag_b;

    // [Submodule 1] Clamp channel A against hi_lim
    min_clamp_unit #(
        .WIDTH(WIDTH)
    ) u_clamp_a (
        .din(a),
        .hi_lim(hi_lim),
        .dout(ca),
        .clamped(flag_a)
    );

    // [Submodule 2] Clamp channel B against hi_lim
    min_clamp_unit #(
        .WIDTH(WIDTH)
    ) u_clamp_b (
        .din(b),
        .hi_lim(hi_lim),
        .dout(cb),
        .clamped(flag_b)
    );

    // [Comb] Assert any_clamped whenever either child channel clamps
    assign any_clamped = flag_a | flag_b;

    // [Seq] Register zero-extended sum of clamped channels with sync reset and enable
    always @(posedge clk) begin
        if (rst)
            sum_q <= {(WIDTH+1){1'b0}};
        else if (en)
            sum_q <= {1'b0, ca} + {1'b0, cb};
    end
endmodule

`resetall
