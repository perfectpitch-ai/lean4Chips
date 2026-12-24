// Syntax Torture Module 02: Full operator matrix, unsigned contagion, context width propagation, and dynamic +: / -: read & write
module st02_expr_signed_ctx_and_slices (
    // [S1] Mixed signed and unsigned ANSI ports of heterogeneous widths
    input  wire signed [3:0] s_a,
    input  wire        [3:0] u_b,
    input  wire        [2:0] idx,
    input  wire        [1:0] sh,
    input  wire        [7:0] base_vec,
    output wire        [5:0] out_reductions,
    output wire signed [3:0] out_bit_xnor,
    output wire        [4:0] out_logic_eq,
    output wire              out_lt_contagion,
    output wire              out_lt_signed,
    output wire signed [3:0] out_ashr,
    output wire signed [3:0] out_lshr,
    output wire              out_carry,
    output wire        [3:0] out_sum4,
    output wire signed [7:0] out_sdiv,
    output wire signed [7:0] out_srem,
    output wire        [5:0] out_rep_concat,
    output wire        [2:0] out_plus_slice,
    output wire        [2:0] out_minus_slice,
    output reg         [7:0] out_patched
);
    // [S2] All 6 unary reduction operators: &, ~&, |, ~|, ^, ~^
    assign out_reductions = {&u_b, ~&u_b, |u_b, ~|u_b, ^u_b, ~^u_b};

    // [S3] Bitwise XNOR (~^) and unary two's-complement negation (-s_a)
    wire signed [3:0] neg_sa = -s_a;
    assign out_bit_xnor = neg_sa ~^ $signed(u_b);

    // [S4] Logical (!, &&, ||), logical equality (==, !=), and 4-state case equality (===, !==)
    assign out_logic_eq = {
        !u_b,
        (s_a && u_b),
        (s_a || u_b),
        (s_a === 4'sb1101),
        (u_b !== 4'b0000)
    };

    // [S5] IEEE 1364-2005 Sec 5.5.1 unsigned contagion trap:
    // Mixing `signed s_a` with `unsigned u_b` forces UNSIGNED comparison; `$signed(u_b)` keeps SIGNED comparison!
    assign out_lt_contagion = (s_a < u_b);
    assign out_lt_signed    = (s_a < $signed(u_b));

    // [S6] Arithmetic right shift (>>> sign-extends signed LHS) vs logical right shift (>> always zero-fills!)
    assign out_ashr = s_a >>> sh;
    assign out_lshr = s_a >> sh;

    // [S7] Context-determined 3-operand addition into 5-bit LHS concatenation {out_carry, out_sum4}
    assign {out_carry, out_sum4} = u_b + $unsigned(s_a) + sh[0];

    // [S8] Signed division (/) and truncating remainder (%) with sign-extension replication {{4{s_a[3]}}, s_a}
    wire signed [7:0] denom_s8 = (s_a == 4'sd0) ? -8'sd3 : $signed({{4{s_a[3]}}, s_a});
    assign out_sdiv = (-8'sd7) / denom_s8;
    assign out_srem = (-8'sd7) % denom_s8;

    // [S9] Multi-bit nested replication and concatenation {2{u_b[1:0], 1'b1}}
    assign out_rep_concat = {2{u_b[1:0], 1'b1}};

    // [S10] Dynamic ascending (+:) and descending (-:) indexed part-selects on RHS
    assign out_plus_slice  = base_vec[idx +: 3];
    assign out_minus_slice = base_vec[idx -: 3];

    // [S11] Procedural dynamic +: and -: partial LHS overwrites
    always @(*) begin
        out_patched = base_vec;
        out_patched[idx +: 2]   = 2'b11;
        out_patched[3'd6 -: 2]  = u_b[1:0];
    end

endmodule
