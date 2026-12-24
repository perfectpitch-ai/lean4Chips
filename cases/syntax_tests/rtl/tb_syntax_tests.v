// Self-checking Icarus Verilog (-g2005) testbench for all 6 Syntax Torture Modules (st01 .. st06)
`timescale 1ns / 1ps

module tb_syntax_tests;
    integer err_cnt;

    // ---------------- st01 wires ----------------
    reg  [7:0] st01_in;
    reg  [3:0] st01_idx;
    wire [3:0] st01_asc_hi;
    wire       st01_asc_lsb;
    wire [3:0] st01_off_mid;
    wire       st01_dyn_bit;
    wire [7:0] st01_const_tag;

    st01_lexical_decl_and_ranges u_st01 (
        .in_byte      (st01_in),
        .dyn_idx      (st01_idx),
        .out_asc_hi   (st01_asc_hi),
        .out_asc_lsb  (st01_asc_lsb),
        .out_off_mid  (st01_off_mid),
        .out_dyn_bit  (st01_dyn_bit),
        .out_const_tag(st01_const_tag)
    );

    // ---------------- st02 wires ----------------
    reg  signed [3:0] st02_sa;
    reg         [3:0] st02_ub;
    reg         [2:0] st02_idx;
    reg         [1:0] st02_sh;
    reg         [7:0] st02_base;
    wire        [5:0] st02_red;
    wire signed [3:0] st02_xnor;
    wire        [4:0] st02_leq;
    wire              st02_lt_u, st02_lt_s;
    wire signed [3:0] st02_ashr, st02_lshr;
    wire              st02_cy;
    wire        [3:0] st02_sum4;
    wire signed [7:0] st02_sdiv, st02_srem;
    wire        [5:0] st02_rep;
    wire        [2:0] st02_ps, st02_ms;
    wire        [7:0] st02_patched;

    st02_expr_signed_ctx_and_slices u_st02 (
        .s_a             (st02_sa),
        .u_b             (st02_ub),
        .idx             (st02_idx),
        .sh              (st02_sh),
        .base_vec        (st02_base),
        .out_reductions  (st02_red),
        .out_bit_xnor    (st02_xnor),
        .out_logic_eq    (st02_leq),
        .out_lt_contagion(st02_lt_u),
        .out_lt_signed   (st02_lt_s),
        .out_ashr        (st02_ashr),
        .out_lshr        (st02_lshr),
        .out_carry       (st02_cy),
        .out_sum4        (st02_sum4),
        .out_sdiv        (st02_sdiv),
        .out_srem        (st02_srem),
        .out_rep_concat  (st02_rep),
        .out_plus_slice  (st02_ps),
        .out_minus_slice (st02_ms),
        .out_patched     (st02_patched)
    );

    // ---------------- st03 wires ----------------
    reg         [1:0] st03_op;
    reg         [7:0] st03_din, st03_mask;
    reg         [3:0] st03_pat;
    reg  signed [7:0] st03_raw;
    wire        [7:0] st03_ssa, st03_rep;
    wire        [3:0] st03_cz, st03_cx, st03_even;
    wire signed [7:0] st03_clip;

    st03_proc_cases_loops_and_funcs u_st03 (
        .op             (st03_op),
        .din            (st03_din),
        .mask           (st03_mask),
        .pat_sel        (st03_pat),
        .raw_s8         (st03_raw),
        .out_ssa_case   (st03_ssa),
        .out_casez_tag  (st03_cz),
        .out_casex_tag  (st03_cx),
        .out_even_bits  (st03_even),
        .out_repeat_fold(st03_rep),
        .out_clipped    (st03_clip)
    );

    // ---------------- st04 wires ----------------
    reg        clk, arst, arst_n, sync_rst, hold;
    wire [3:0] st04_lfsr, st04_acnt, st04_aacc, st04_neg;
    wire       st04_wrap;

    st04_seq_clocks_resets_and_beacon u_st04 (
        .clk             (clk),
        .arst            (arst),
        .arst_n          (arst_n),
        .sync_rst        (sync_rst),
        .hold            (hold),
        .out_beacon_lfsr (st04_lfsr),
        .out_arst_cnt    (st04_acnt),
        .out_arstn_acc   (st04_aacc),
        .out_arstn_wrap  (st04_wrap),
        .out_negedge_snap(st04_neg)
    );

    // ---------------- st05 wires ----------------
    reg        st05_rst, st05_we, st05_oea, st05_oeb;
    reg  [1:0] st05_wa, st05_ra0, st05_ra1;
    reg  [7:0] st05_wd, st05_da, st05_db;
    wire [7:0] st05_rd0, st05_rd1, st05_bus;
    wire       st05_hz;

    st05_mem2d_and_tribus u_st05 (
        .clk         (clk),
        .rst         (st05_rst),
        .we          (st05_we),
        .waddr       (st05_wa),
        .wdata       (st05_wd),
        .raddr0      (st05_ra0),
        .raddr1      (st05_ra1),
        .oe_a        (st05_oea),
        .drv_a       (st05_da),
        .oe_b        (st05_oeb),
        .drv_b       (st05_db),
        .rdata0      (st05_rd0),
        .rdata1      (st05_rd1),
        .tri_bus_obs (st05_bus),
        .tri_is_highz(st05_hz)
    );

    // ---------------- st06 wires ----------------
    reg  signed [3:0]  st06_sn4;
    reg         [7:0]  st06_uw8;
    reg         [11:0] st06_lanes_in;
    wire        [3:0]  st06_c2, st06_trunc4;
    wire        [7:0]  st06_pow, st06_gcase;
    wire        [11:0] st06_lanes_out;
    wire        [9:0]  st06_ext10;

    st06_generate_and_port_adapt_top u_st06 (
        .s_narrow4           (st06_sn4),
        .u_wide8             (st06_uw8),
        .packed_lanes        (st06_lanes_in),
        .out_clog2_probe     (st06_c2),
        .out_pow_probe       (st06_pow),
        .out_gen_lanes       (st06_lanes_out),
        .out_gen_case        (st06_gcase),
        .out_sub_sign_ext_u10(st06_ext10),
        .out_sub_trunc_u4    (st06_trunc4)
    );

    initial begin
        err_cnt = 0;
        clk = 0; arst = 0; arst_n = 1; sync_rst = 0; hold = 0;
        st05_rst = 0; st05_we = 0; st05_wa = 0; st05_wd = 0; st05_ra0 = 0; st05_ra1 = 1;
        st05_oea = 0; st05_da = 8'h3C; st05_oeb = 0; st05_db = 8'h5A;

        // 1. Test st01
        st01_in = 8'hC3; // 1100_0011 -> xor 5A = 1001_1001 -> [5:2] = 4'b0110 = 6
        st01_idx = 4'd11; // out-of-bounds -> 1'bx
        #1;
        if (st01_asc_hi !== 4'hC || st01_asc_lsb !== 1'b1 || st01_off_mid !== 4'h6 ||
            st01_dyn_bit !== 1'bx || st01_const_tag !== 8'hEB) begin
            $display("ERR st01: hi=%h lsb=%b mid=%h dyn=%b tag=%h",
                     st01_asc_hi, st01_asc_lsb, st01_off_mid, st01_dyn_bit, st01_const_tag);
            err_cnt = err_cnt + 1;
        end

        // 2. Test st02
        st02_sa = -4'sd3; // 4'sb1101 (unsigned 13)
        st02_ub = 4'd2;   // 4'b0010
        st02_idx = 3'd3;
        st02_sh = 2'd1;
        st02_base = 8'b1101_0110;
        #1;
        if (st02_lt_u !== 1'b0 || st02_lt_s !== 1'b1 ||
            st02_ashr !== -4'sd2 || st02_lshr !== 4'sd6 ||
            {st02_cy, st02_sum4} !== 5'd16 ||
            st02_sdiv !== 8'sd2 || st02_srem !== -8'sd1) begin
            $display("ERR st02: lt_u=%b lt_s=%b ashr=%d lshr=%d sum5=%d sdiv=%d srem=%d",
                     st02_lt_u, st02_lt_s, st02_ashr, st02_lshr, {st02_cy, st02_sum4}, st02_sdiv, st02_srem);
            err_cnt = err_cnt + 1;
        end

        // 3. Test st03
        st03_op = 2'b11; // hits pre-default + TRI_CONST (10)
        st03_din = 8'hA4;
        st03_mask = 8'h0F;
        st03_pat = 4'b1x01;
        st03_raw = -8'sd90;
        #1;
        if (st03_cz !== 4'hA || st03_cx !== 4'hD || st03_clip !== -8'sd32) begin
            $display("ERR st03: cz=%h cx=%h clip=%d", st03_cz, st03_cx, st03_clip);
            err_cnt = err_cnt + 1;
        end

        // 4. Test st04 + st05 across clock edges & async resets
        arst = 1; arst_n = 0; sync_rst = 1; st05_rst = 1;
        #2; clk = 1; #2; clk = 0; #2;
        if (st04_lfsr !== 4'b1001 || st04_acnt !== 4'd0 || st04_aacc !== 4'd0 ||
            st04_neg !== 4'hF || st05_rd0 !== 8'hA0 || st05_rd1 !== 8'hA1 ||
            st05_hz !== 1'b1) begin
            $display("ERR st04/05 reset: lfsr=%b rd0=%h hz=%b", st04_lfsr, st05_rd0, st05_hz);
            err_cnt = err_cnt + 1;
        end

        arst = 0; arst_n = 1; sync_rst = 0; st05_rst = 0;
        st05_we = 1; st05_wa = 2'd2; st05_wd = 8'h7E; st05_ra0 = 2'd2;
        st05_oea = 1; st05_oeb = 1; // Contention between 8'h3C and 8'h5A -> 0x3C ^ 0x5A = 0x66 conflict bits -> 'bx!
        #2; clk = 1; #2; clk = 0; #2;
        if (st04_lfsr !== 4'b0011 || st04_acnt !== 4'd1 || st05_rd0 !== 8'h7E ||
            st05_bus !== 8'b0xx1_1xx0) begin
            $display("ERR st04/05 step: lfsr=%b acnt=%d rd0=%h bus=%b",
                     st04_lfsr, st04_acnt, st05_rd0, st05_bus);
            err_cnt = err_cnt + 1;
        end

        // 5. Test st06 port sign-extension & truncation
        st06_sn4 = -4'sd3; // 4'sb1101 -> sign-extended to 6'b111101 (61), 61 - 2 = 59 (10'd59)
        st06_uw8 = 8'hD3;  // truncated to 6'h13 (19), 19 + 5 = 24 (7'h18) -> truncated to 4'h8!
        st06_lanes_in = 12'h321;
        #1;
        if (st06_c2 !== 4'd4 || st06_pow !== 8'd8 ||
            st06_ext10 !== 10'd59 || st06_trunc4 !== 4'h8) begin
            $display("ERR st06: c2=%d pow=%d ext10=%d trunc4=%h",
                     st06_c2, st06_pow, st06_ext10, st06_trunc4);
            err_cnt = err_cnt + 1;
        end

        $display("SYNTAX_TORTURE_SIM_DONE err_cnt=%0d", err_cnt);
        if (err_cnt != 0) $finish_and_return(1);
        $finish;
    end
endmodule
