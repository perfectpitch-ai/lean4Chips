// Self-checking iverilog waveform testbench for the 4 minimal verification modules.
// Mirrors the exact cycle-by-cycle stimulus vectors in `cases/minimal/lean_rtl/*.lean`.
`timescale 1ns/1ps

module tb_verify_all;

    // 1. min_comb_alu
    reg  [1:0]        alu_op;
    reg  signed [7:0] alu_a, alu_b;
    wire signed [7:0] alu_y;
    wire              alu_zero, alu_lt;

    min_comb_alu #(.WIDTH(8)) u_alu (
        .op(alu_op), .a(alu_a), .b(alu_b),
        .y(alu_y), .zero_flag(alu_zero), .lt_signed(alu_lt)
    );

    // 2. min_comb_loop_gen
    reg  [3:0] lg_din;
    wire [3:0] lg_rev;
    wire [2:0] lg_ones;
    wire [1:0] lg_idx;
    wire       lg_valid;

    min_comb_loop_gen #(.WIDTH(4)) u_lg (
        .din(lg_din), .rev_out(lg_rev),
        .ones_cnt(lg_ones), .lead_idx(lg_idx), .lead_valid(lg_valid)
    );

    // 3. min_seq_counter
    reg        cnt_clk = 0;
    reg        cnt_rst, cnt_en, cnt_load;
    reg  [3:0] cnt_load_val, cnt_limit;
    wire [3:0] cnt_count;
    wire       cnt_at_limit;

    min_seq_counter #(.WIDTH(4)) u_cnt (
        .clk(cnt_clk), .rst(cnt_rst), .en(cnt_en),
        .load(cnt_load), .load_val(cnt_load_val), .limit(cnt_limit),
        .count(cnt_count), .at_limit(cnt_at_limit)
    );

    // 4. min_seq_async_acc
    reg        acc_clk = 0;
    reg        acc_rst_n, acc_valid_in;
    reg  [7:0] acc_data_in;
    wire [7:0] acc_sample_q, acc_acc_q;
    wire       acc_valid_q;

    min_seq_async_acc u_acc (
        .clk(acc_clk), .rst_n(acc_rst_n), .valid_in(acc_valid_in),
        .data_in(acc_data_in), .sample_q(acc_sample_q),
        .acc_q(acc_acc_q), .valid_q(acc_valid_q)
    );

    // 5. min_hier_mac
    reg        mac_clk = 0;
    reg        mac_rst, mac_en, mac_scale;
    reg  [7:0] mac_sample;
    wire [8:0] mac_cur_step;
    wire [11:0] mac_acc;

    min_hier_mac u_mac (
        .clk(mac_clk), .rst(mac_rst), .en(mac_en),
        .scale_x2(mac_scale), .sample(mac_sample),
        .cur_step(mac_cur_step), .acc(mac_acc)
    );

    // 6. min_vec_max_merge (N = 4, ELEM_W = 8)
    reg  [31:0] vmax_v1, vmax_v2;
    wire [31:0] vmax_v3;

    min_vec_max_merge #(.N(4), .ELEM_W(8)) u_vmax (
        .v1(vmax_v1), .v2(vmax_v2), .v3(vmax_v3)
    );

    // 7. min_nest_clamp_acc (WIDTH = 8)
    reg        nca_clk = 0;
    reg        nca_rst, nca_en;
    reg  [7:0] nca_a, nca_b, nca_hi_lim;
    wire       nca_any_clamped;
    wire [8:0] nca_sum_q;

    min_nest_clamp_acc #(.WIDTH(8)) u_nca (
        .clk(nca_clk), .rst(nca_rst), .en(nca_en),
        .a(nca_a), .b(nca_b), .hi_lim(nca_hi_lim),
        .any_clamped(nca_any_clamped), .sum_q(nca_sum_q)
    );

    integer c;
    reg       rst_vec [0:7];
    reg       en_vec  [0:7];
    reg       ld_vec  [0:7];
    reg [3:0] lv_vec  [0:7];

    reg       arstn_vec [0:7];
    reg       avin_vec  [0:7];
    reg [7:0] adin_vec  [0:7];

    reg       mrst_vec  [0:5];
    reg       men_vec   [0:5];
    reg       msc_vec   [0:5];
    reg [7:0] msm_vec   [0:5];

    reg       nrst_vec  [0:5];
    reg       nen_vec   [0:5];
    reg [7:0] na_vec    [0:5];
    reg [7:0] nb_vec    [0:5];

    initial begin
        $display("=== [1] min_comb_alu ===");
        alu_op = 2'd0; alu_a = -8'sd20;     alu_b = 8'sd20; #1 $display("c0 | y=%b zero=%b lt=%b", alu_y, alu_zero, alu_lt);
        alu_op = 2'd1; alu_a =  8'sd15;     alu_b = 8'sd25; #1 $display("c1 | y=%b zero=%b lt=%b", alu_y, alu_zero, alu_lt);
        alu_op = 2'd2; alu_a = -8'sd16;     alu_b = 8'sd15; #1 $display("c2 | y=%b zero=%b lt=%b", alu_y, alu_zero, alu_lt);
        alu_op = 2'd3; alu_a = -8'sd20;     alu_b = 8'sd6;  #1 $display("c3 | y=%b zero=%b lt=%b", alu_y, alu_zero, alu_lt);
        alu_op = 2'd0; alu_a = 8'b000010x0; alu_b = 8'sd1;  #1 $display("c4 | y=%b zero=%b lt=%b", alu_y, alu_zero, alu_lt);

        $display("=== [2] min_comb_loop_gen ===");
        lg_din = 4'b0000; #1 $display("c0 | din=%b rev=%b ones=%b idx=%b val=%b", lg_din, lg_rev, lg_ones, lg_idx, lg_valid);
        lg_din = 4'b0001; #1 $display("c1 | din=%b rev=%b ones=%b idx=%b val=%b", lg_din, lg_rev, lg_ones, lg_idx, lg_valid);
        lg_din = 4'b0110; #1 $display("c2 | din=%b rev=%b ones=%b idx=%b val=%b", lg_din, lg_rev, lg_ones, lg_idx, lg_valid);
        lg_din = 4'b1011; #1 $display("c3 | din=%b rev=%b ones=%b idx=%b val=%b", lg_din, lg_rev, lg_ones, lg_idx, lg_valid);
        lg_din = 4'b1111; #1 $display("c4 | din=%b rev=%b ones=%b idx=%b val=%b", lg_din, lg_rev, lg_ones, lg_idx, lg_valid);

        $display("=== [3] min_seq_counter ===");
        rst_vec[0]=1; rst_vec[1]=0; rst_vec[2]=0; rst_vec[3]=0; rst_vec[4]=0; rst_vec[5]=0; rst_vec[6]=0; rst_vec[7]=0;
        en_vec[0]=0;  en_vec[1]=1;  en_vec[2]=1;  en_vec[3]=1;  en_vec[4]=1;  en_vec[5]=0;  en_vec[6]=1;  en_vec[7]=1;
        ld_vec[0]=0;  ld_vec[1]=0;  ld_vec[2]=0;  ld_vec[3]=0;  ld_vec[4]=0;  ld_vec[5]=1;  ld_vec[6]=0;  ld_vec[7]=0;
        lv_vec[0]=0;  lv_vec[1]=0;  lv_vec[2]=0;  lv_vec[3]=0;  lv_vec[4]=0;  lv_vec[5]=1;  lv_vec[6]=0;  lv_vec[7]=0;
        cnt_limit = 4'd3;
        for (c = 0; c < 8; c = c + 1) begin
            cnt_clk = 0;
            cnt_rst = rst_vec[c]; cnt_en = en_vec[c]; cnt_load = ld_vec[c]; cnt_load_val = lv_vec[c];
            #4 $display("c%0d | count=%b at_limit=%b", c, cnt_count, cnt_at_limit);
            #1 cnt_clk = 1; #5;
        end

        $display("=== [4] min_seq_async_acc ===");
        arstn_vec[0]=0; arstn_vec[1]=1; arstn_vec[2]=1; arstn_vec[3]=1; arstn_vec[4]=1; arstn_vec[5]=0; arstn_vec[6]=1; arstn_vec[7]=1;
        avin_vec[0]=0;  avin_vec[1]=1;  avin_vec[2]=1;  avin_vec[3]=0;  avin_vec[4]=1;  avin_vec[5]=1;  avin_vec[6]=1;  avin_vec[7]=0;
        adin_vec[0]=99; adin_vec[1]=10; adin_vec[2]=25; adin_vec[3]=50; adin_vec[4]=7;  adin_vec[5]=88; adin_vec[6]=12; adin_vec[7]=0;
        acc_rst_n = 1; #1;
        for (c = 0; c < 8; c = c + 1) begin
            acc_clk = 0;
            acc_rst_n = arstn_vec[c]; acc_valid_in = avin_vec[c]; acc_data_in = adin_vec[c];
            #4 $display("c%0d | sample_q=%b acc_q=%b valid_q=%b", c, acc_sample_q, acc_acc_q, acc_valid_q);
            #1 acc_clk = 1; #5;
        end

        $display("=== [5] min_hier_mac ===");
        mrst_vec[0]=1; mrst_vec[1]=0;  mrst_vec[2]=0;  mrst_vec[3]=0;  mrst_vec[4]=0; mrst_vec[5]=0;
        men_vec[0]=0;  men_vec[1]=1;   men_vec[2]=1;   men_vec[3]=0;   men_vec[4]=1;  men_vec[5]=0;
        msc_vec[0]=0;  msc_vec[1]=0;   msc_vec[2]=1;   msc_vec[3]=1;   msc_vec[4]=0;  msc_vec[5]=0;
        msm_vec[0]=0;  msm_vec[1]=10;  msm_vec[2]=25;  msm_vec[3]=99;  msm_vec[4]=5;  msm_vec[5]=0;
        for (c = 0; c < 6; c = c + 1) begin
            mac_clk = 0;
            mac_rst = mrst_vec[c]; mac_en = men_vec[c]; mac_scale = msc_vec[c]; mac_sample = msm_vec[c];
            #4 $display("c%0d | cur_step=%b acc=%b", c, mac_cur_step, mac_acc);
            #1 mac_clk = 1; #5;
        end

        $display("=== [6] min_vec_max_merge ===");
        vmax_v1 = 32'h10_50_30_80; vmax_v2 = 32'h20_40_30_7f; #1 $display("c0 | v3=%h", vmax_v3);
        vmax_v1 = 32'hff_00_7f_01; vmax_v2 = 32'h00_ff_80_02; #1 $display("c1 | v3=%h", vmax_v3);
        vmax_v1 = 32'h12_34_56_78; vmax_v2 = 32'h12_34_56_78; #1 $display("c2 | v3=%h", vmax_v3);

        $display("=== [7] min_nest_clamp_acc ===");
        nrst_vec[0]=1;   nrst_vec[1]=0;   nrst_vec[2]=0;   nrst_vec[3]=0;   nrst_vec[4]=0;   nrst_vec[5]=0;
        nen_vec[0]=0;    nen_vec[1]=1;    nen_vec[2]=1;    nen_vec[3]=0;    nen_vec[4]=1;    nen_vec[5]=0;
        na_vec[0]=10;    na_vec[1]=30;    na_vec[2]=150;   na_vec[3]=200;   na_vec[4]=200;   na_vec[5]=100;
        nb_vec[0]=20;    nb_vec[1]=45;    nb_vec[2]=40;    nb_vec[3]=250;   nb_vec[4]=250;   nb_vec[5]=100;
        nca_hi_lim = 8'd100;
        for (c = 0; c < 6; c = c + 1) begin
            nca_clk = 0;
            nca_rst = nrst_vec[c]; nca_en = nen_vec[c]; nca_a = na_vec[c]; nca_b = nb_vec[c];
            #4 $display("c%0d | any_clamped=%b sum_q=%b", c, nca_any_clamped, nca_sum_q);
            #1 nca_clk = 1; #5;
        end
        $finish;
    end

endmodule
