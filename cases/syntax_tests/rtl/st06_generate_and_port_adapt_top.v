// Syntax Torture Module 06: $clog2, 2**EXP, naked Verilog-2005 generate (for/if/case), defparam, and width/sign-mismatched submodule ports
// [S1] Parameterized child module with unsigned input `x_u` and signed output `y_s`
module st06_bias_sub #(
    parameter integer W = 6,
    parameter signed [7:0] BIAS = -8'sd2
) (
    input  wire        [W-1:0] x_u,
    output wire signed [W:0]   y_s,
    output wire                unused_parity
);
    // Zero-extend `x_u` to (W+1)-bit signed value, then add signed parameter `BIAS` truncated/resized to (W+1) bits
    wire signed [W:0] x_s   = $signed({1'b0, x_u});
    wire signed [W:0] bias_s = BIAS;
    assign y_s           = x_s + bias_s;
    assign unused_parity = ^x_u;
endmodule

module st06_generate_and_port_adapt_top #(
    // [S2] Parameters exercising $clog2(DEPTH) and power operator (2 ** EXP)
    parameter integer DEPTH    = 12,
    parameter integer EXP      = 3,
    parameter integer LANES    = 3,
    parameter integer USE_INV  = 1,
    parameter integer MUX_MODE = 2
) (
    input  wire signed [3:0]              s_narrow4,
    input  wire        [7:0]              u_wide8,
    input  wire        [LANES*4-1:0]      packed_lanes,
    output wire        [$clog2(DEPTH)-1:0] out_clog2_probe,
    output wire        [7:0]              out_pow_probe,
    output wire        [LANES*4-1:0]      out_gen_lanes,
    output wire        [7:0]              out_gen_case,
    output wire        [9:0]              out_sub_sign_ext_u10,
    output wire        [3:0]              out_sub_trunc_u4
);
    // [S3] Compile-time $clog2(12) = 4 and power 2 ** 3 = 8 probes
    localparam integer ADDR_W = $clog2(DEPTH);
    localparam integer POW_V  = 2 ** EXP;
    assign out_clog2_probe = ADDR_W;
    assign out_pow_probe   = POW_V;

    // [S4] Verilog-2005 naked `generate for` + nested `if-else` (omitting outer `generate ... endgenerate` keywords!)
    genvar g;
    for (g = 0; g < LANES; g = g + 1) begin : g_lane
        wire [3:0] slice_g = packed_lanes[g*4 +: 4];
        if (USE_INV != 0) begin : g_inv
            assign out_gen_lanes[g*4 +: 4] = ~slice_g + g[3:0];
        end else begin : g_pass
            assign out_gen_lanes[g*4 +: 4] = slice_g;
        end
    end

    // [S5] Verilog-2005 naked `generate case` selecting hardware datapath at elaboration time
    case (MUX_MODE)
        0: assign out_gen_case = u_wide8;
        1: assign out_gen_case = ~u_wide8;
        default: assign out_gen_case = {u_wide8[3:0], u_wide8[7:4]} ^ 8'h3C;
    endcase

    // [S6] Submodule instantiation #1: IEEE 1364-2005 Sec 12.3.3 port width & signedness mismatch!
    // - Input `.x_u(s_narrow4)`: 4-bit SIGNED actual -> 6-bit UNSIGNED formal (MUST sign-extend 4->6, e.g. -3 -> 6'd61!)
    // - Output `.y_s(out_sub_sign_ext_u10)`: 7-bit SIGNED formal -> 10-bit UNSIGNED actual (MUST sign-extend 7->10!)
    // - Output `.unused_parity()` left intentionally unconnected!
    st06_bias_sub #(
        .W(6),
        .BIAS(-8'sd2)
    ) u_sub_ext (
        .x_u          (s_narrow4),
        .y_s          (out_sub_sign_ext_u10),
        .unused_parity()
    );

    // [S7] Submodule instantiation #2 with `defparam` override and bidirectional port truncation (8->6 on input, 7->4 on output)
    defparam u_sub_trunc.BIAS = 8'sd5;
    st06_bias_sub #(
        .W(6)
    ) u_sub_trunc (
        .x_u          (u_wide8),
        .y_s          (out_sub_trunc_u4),
        .unused_parity()
    );

endmodule
