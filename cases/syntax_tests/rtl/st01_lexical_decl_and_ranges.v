// Syntax Torture Module 01: Lexical literals, macros, non-ANSI ports, ascending [0:7] & offset [11:4] ranges, uwire, and orphan internal logic
`begin_keywords "1364-2005"
`default_nettype none

// [S1] Preprocessor macros: object-like, parameterized function-like, and conditional compilation
`define TAG_BIN 8'b1010_0101
`define MIX_XOR(a, b) ((a) ^ (b))

`ifdef USE_ALT_MASK
  `define ACTIVE_MASK 8'h33
`else
  `define ACTIVE_MASK 8'h5A
`endif

// [S2] Traditional non-ANSI (Verilog-1995 style) module header with port declarations in body
module st01_lexical_decl_and_ranges (
    in_byte,
    dyn_idx,
    out_asc_hi,
    out_asc_lsb,
    out_off_mid,
    out_dyn_bit,
    out_const_tag
);
    parameter [7:0] EXTRA_K = 8'o125; // Octal literal 0125 = 8'h55
    localparam signed [7:0] NEG_FIVE = -8'sd5; // Signed decimal literal = 8'shFB

    input  wire [7:0] in_byte;
    input  wire [3:0] dyn_idx;
    output wire [3:0] out_asc_hi;
    output wire       out_asc_lsb;
    output wire [3:0] out_off_mid;
    output wire       out_dyn_bit;
    output wire [7:0] out_const_tag;

    // [S3] Big-endian ascending vector [0:7] (bit 0 is MSB, bit 7 is LSB!)
    wire [0:7] asc_bus = in_byte;

    // [S4] Verilog-2005 single-driver `uwire` with non-zero descending range [11:4] and attribute
    (* keep = "true" *) uwire [11:4] off_bus = `MIX_XOR(in_byte, `ACTIVE_MASK);

    // [S5] Completely disconnected internal orphan logic (drives no output port at all)
    (* unused = "orphan" *) wire [15:0] orphan_dead_calc = {8'o252, 8'd170} + 16'hCAFE;

    // [S6] Ascending range part-select [0:3] (extracts top 4 MSB bits) and bit-select [7] (extracts LSB)
    assign out_asc_hi  = asc_bus[0:3];
    assign out_asc_lsb = asc_bus[7];

    // [S7] Non-zero offset range part-select [9:6] (extracts middle 4 bits [5:2] of XOR result)
    assign out_off_mid = off_bus[9:6];

    // [S8] Dynamic bit-select (returns 1'bx when dyn_idx >= 8 or contains x/z)
    assign out_dyn_bit = in_byte[dyn_idx];

    // [S9] Port-independent constant expression mixing binary, octal, and signed decimal literals
    assign out_const_tag = (`TAG_BIN ^ EXTRA_K) + $unsigned(NEG_FIVE);

endmodule

`undef TAG_BIN
`undef MIX_XOR
`undef ACTIVE_MASK
`default_nettype wire
`end_keywords
