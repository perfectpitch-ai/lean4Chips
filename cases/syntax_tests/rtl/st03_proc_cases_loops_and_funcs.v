// Syntax Torture Module 03: Combinational blocks, SSA blocking overwrite, functions (constant & automatic), case/casez/casex, stepped for & repeat
module st03_proc_cases_loops_and_funcs (
    // [S1] Combinational control, pattern matching, and signed clipping ports
    input  wire        [1:0] op,
    input  wire        [7:0] din,
    input  wire        [7:0] mask,
    input  wire        [3:0] pat_sel,
    input  wire signed [7:0] raw_s8,
    output reg         [7:0] out_ssa_case,
    output reg         [3:0] out_casez_tag,
    output reg         [3:0] out_casex_tag,
    output reg         [3:0] out_even_bits,
    output reg         [7:0] out_repeat_fold,
    output wire signed [7:0] out_clipped
);
    // [S2] Compile-time constant function evaluated inside `localparam`
    function integer tri_sum;
        input integer n;
        integer t;
        begin
            tri_sum = 0;
            for (t = 1; t <= n; t = t + 1)
                tri_sum = tri_sum + t;
        end
    endfunction

    localparam [7:0] TRI_CONST = tri_sum(4); // 1 + 2 + 3 + 4 = 10 (8'h0A)

    // [S3] Traditional Verilog-1995 pure combinational function (4-bit binary to Gray code)
    function [3:0] gray4;
        input [3:0] b;
        begin
            gray4 = b ^ (b >> 1);
        end
    endfunction

    // [S4] Verilog-2001/2005 ANSI `function automatic` with signed relational clamping
    function automatic signed [7:0] clip_s8 (
        input signed [7:0] x,
        input signed [7:0] lo,
        input signed [7:0] hi
    );
        begin
            if (x < lo)
                clip_s8 = lo;
            else if (x > hi)
                clip_s8 = hi;
            else
                clip_s8 = x;
        end
    endfunction

    assign out_clipped = clip_s8(raw_s8, -8'sd32, 8'sd32);

    // [S5] Explicit sensitivity list, named block with local variable, sequential `=` overwrites, and pre-defaulted incomplete `case`
    always @(op or din or mask) begin : blk_ssa
        reg [7:0] tmp;
        tmp = din;
        tmp = tmp ^ mask;
        tmp[3:0] = gray4(tmp[7:4]);
        out_ssa_case = tmp + TRI_CONST; // Pre-default prevents latch when op == 2'b11!
        case (op)
            2'b00: out_ssa_case = tmp;
            2'b01: out_ssa_case = {tmp[3:0], tmp[7:4]};
            2'b10: out_ssa_case = ~tmp;
        endcase
    end

    // [S6] Overlapping-priority `casez` (with `?` and `z` wildcards) and `casex`
    always @(*) begin
        casez (pat_sel)
            4'b1???: out_casez_tag = 4'hA;
            4'b01z?: out_casez_tag = 4'hB;
            4'b001?: out_casez_tag = 4'hC;
            default: out_casez_tag = 4'h0;
        endcase

        casex (pat_sel)
            4'b1x0?: out_casex_tag = 4'hD;
            4'b01??: out_casex_tag = 4'hE;
            default: out_casex_tag = 4'hF;
        endcase
    end

    // [S7] Downward stepped `for` loop (`i = 6; i >= 0; i = i - 2`) and bounded `repeat (3)` loop
    integer i;
    always @(*) begin : blk_loops
        reg [7:0] acc;
        out_even_bits = 4'b0000;
        for (i = 6; i >= 0; i = i - 2) begin
            out_even_bits[i / 2] = din[i];
        end

        acc = din;
        repeat (3) begin
            acc = {acc[6:0], acc[7]} ^ 8'h1B;
        end
        out_repeat_fold = acc;
    end

endmodule
