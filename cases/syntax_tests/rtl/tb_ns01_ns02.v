`timescale 1ns/1ps

// Self-checking simulation driver for NS01 (normal mode) and NS02 (behavioral LUT IP)
module tb_ns01_ns02;
    reg        clk;
    reg        rst;
    reg        push;
    reg        pop;
    reg  [7:0] din;
    wire       full;
    wire       empty;
    wire [2:0] count;
    wire [7:0] last_push;

    reg        rd_en;
    reg  [2:0] rd_addr;
    wire [7:0] boot_tag;
    wire [7:0] comb_preview;
    wire [7:0] rd_data;

    ns01_fifo_guard_debug u_ns01 (
        .clk       (clk),
        .rst       (rst),
        .push      (push),
        .pop       (pop),
        .din       (din),
        .full      (full),
        .empty     (empty),
        .count     (count),
        .last_push (last_push)
    );

    ns02_sim_only_lut_ip u_ns02 (
        .clk          (clk),
        .rd_en        (rd_en),
        .rd_addr      (rd_addr),
        .boot_tag     (boot_tag),
        .comb_preview (comb_preview),
        .rd_data      (rd_data)
    );

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    task step_ns01;
        input       r;
        input       ps;
        input       pp;
        input [7:0] d;
        begin
            rst  = r;
            push = ps;
            pop  = pp;
            din  = d;
            @(negedge clk);
        end
    endtask

    initial begin
        rd_en   = 1'b0;
        rd_addr = 3'd0;
        // Cycle 0 (posedge t=5): reset
        step_ns01(1'b1, 1'b0, 1'b0, 8'h00);
        // Cycles 1..4 (posedge t=15,25,35,45): 4 pushes -> fills FIFO to 4
        step_ns01(1'b0, 1'b1, 1'b0, 8'ha1);
        step_ns01(1'b0, 1'b1, 1'b0, 8'hb2);
        step_ns01(1'b0, 1'b1, 1'b0, 8'hc3);
        step_ns01(1'b0, 1'b1, 1'b0, 8'hd4);
        // Cycle 5 (posedge t=55): simultaneous push+pop when full (legal, count stays 4)
        step_ns01(1'b0, 1'b1, 1'b1, 8'he5);
        // Cycle 6 (posedge t=65): pop only -> count becomes 3
        step_ns01(1'b0, 1'b0, 1'b1, 8'h00);
        pop = 1'b0;
        $display("[NS01 SUMMARY] full=%b empty=%b count=%0d last_push=%h", full, empty, count, last_push);

        // Exercise NS02 reads across initialized, uninitialized (@04 skipped addr 3), and partial-X (addr 5) slots
        rd_en = 1'b1;
        rd_addr = 3'd0; @(negedge clk); $display("[NS02 RD0] tag=%h rd=%h", boot_tag, rd_data);
        rd_addr = 3'd2; @(negedge clk); $display("[NS02 RD2] tag=%h rd=%h", boot_tag, rd_data);
        rd_addr = 3'd3; @(negedge clk); $display("[NS02 RD3] tag=%h rd=%h", boot_tag, rd_data);
        rd_addr = 3'd4; @(negedge clk); $display("[NS02 RD4] tag=%h rd=%h", boot_tag, rd_data);
        rd_addr = 3'd5; @(negedge clk); $display("[NS02 RD5] tag=%h rd=%h", boot_tag, rd_data);
        $finish;
    end
endmodule
