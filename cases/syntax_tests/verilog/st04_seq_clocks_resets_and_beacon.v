// Syntax Torture Module 04: Zero-data-input autonomous LFSR beacon, orphan state machine, async posedge/negedge resets, and negedge clk
module st04_seq_clocks_resets_and_beacon (
    // [S1] Minimal control-only inputs (zero external data payload inputs!)
    input  wire       clk,
    input  wire       arst,
    input  wire       arst_n,
    input  wire       sync_rst,
    input  wire       hold,
    output wire [3:0] out_beacon_lfsr,
    output reg  [3:0] out_arst_cnt,
    output reg  [3:0] out_arstn_acc,
    output reg        out_arstn_wrap,
    output reg  [3:0] out_negedge_snap
);
    // [S2] Declaration-initialized autonomous 4-bit LFSR register + completely disconnected orphan register
    reg [3:0] beacon_lfsr    = 4'b1001;
    reg [7:0] orphan_ghost_q = 8'h3C;

    // [S3] Orphan sequential process: runs every posedge clk, never observed by any output port
    always @(posedge clk) begin
        orphan_ghost_q <= orphan_ghost_q + 8'd5;
    end

    // [S4] Synchronous reset + hold enable autonomous Fibonacci LFSR (`x^4 + x^3 + 1`)
    always @(posedge clk) begin
        if (sync_rst)
            beacon_lfsr <= 4'b1001;
        else if (!hold)
            beacon_lfsr <= {beacon_lfsr[2:0], beacon_lfsr[3] ^ beacon_lfsr[2]};
    end

    assign out_beacon_lfsr = beacon_lfsr;

    // [S5] Asynchronous active-high reset sequential block (`always @(posedge clk or posedge arst)`)
    always @(posedge clk or posedge arst) begin
        if (arst)
            out_arst_cnt <= 4'd0;
        else if (!hold)
            out_arst_cnt <= out_arst_cnt + 4'd1;
    end

    // [S6] Asynchronous active-low reset sequential block (`always @(posedge clk or negedge arst_n)`) with LHS concatenation NBA
    always @(posedge clk or negedge arst_n) begin
        if (!arst_n) begin
            out_arstn_wrap <= 1'b0;
            out_arstn_acc  <= 4'd0;
        end else begin
            {out_arstn_wrap, out_arstn_acc} <= {1'b0, out_arstn_acc} + {1'b0, beacon_lfsr};
        end
    end

    // [S7] Negative-edge triggered shadow register (`always @(negedge clk)`)
    always @(negedge clk) begin
        if (sync_rst)
            out_negedge_snap <= 4'hF;
        else
            out_negedge_snap <= ~beacon_lfsr;
    end

endmodule
