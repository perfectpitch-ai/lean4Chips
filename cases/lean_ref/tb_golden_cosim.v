// Self-checking Icarus Verilog (-g2005) co-simulation testbench for all 10 Phase 0 golden modules.
// Every assertion here is mirrored 1-to-1 by compile-time `decide` theorems in `GoldenCases/CoSimCheck.lean`.
`timescale 1ns/1ps

module tb_golden_cosim;

    integer err_cnt = 0;

    // 1. sync_reset (N=2)
    reg  sr_clk = 0, sr_rst = 1;
    wire sr_out;
    sync_reset #(.N(2)) u_sr (.clk(sr_clk), .rst(sr_rst), .out(sr_out));

    // 2. serv_aligner
    reg         al_clk = 0, al_rst = 1, al_cyc = 0, al_wb_ack = 0;
    reg  [31:0] al_adr = 0, al_wb_rdt = 0;
    wire [31:0] al_rdt, al_wb_adr;
    wire        al_ack, al_wb_cyc;
    serv_aligner u_al (
        .clk(al_clk), .rst(al_rst),
        .i_ibus_adr(al_adr), .i_ibus_cyc(al_cyc), .o_ibus_rdt(al_rdt), .o_ibus_ack(al_ack),
        .o_wb_ibus_adr(al_wb_adr), .o_wb_ibus_cyc(al_wb_cyc), .i_wb_ibus_rdt(al_wb_rdt), .i_wb_ibus_ack(al_wb_ack)
    );

    // 3. serv_alu (W=4)
    reg        alu_clk = 0, alu_en = 0, alu_cnt0 = 0, alu_sub = 0, alu_ceq = 0, alu_csig = 0;
    reg  [1:0] alu_bop = 0;
    reg  [2:0] alu_sel = 0;
    reg  [3:0] alu_rs1 = 0, alu_opb = 0, alu_buf = 0;
    wire       alu_cmp;
    wire [3:0] alu_rd;
    serv_alu #(.W(4)) u_alu (
        .clk(alu_clk), .i_en(alu_en), .i_cnt0(alu_cnt0), .o_cmp(alu_cmp),
        .i_sub(alu_sub), .i_bool_op(alu_bop), .i_cmp_eq(alu_ceq), .i_cmp_sig(alu_csig),
        .i_rd_sel(alu_sel), .i_rs1(alu_rs1), .i_op_b(alu_opb), .i_buf(alu_buf), .o_rd(alu_rd)
    );

    // 4. priority_encoder (WIDTH=8, MSB high priority)
    reg  [7:0] pe_in = 0;
    wire       pe_val;
    wire [2:0] pe_enc;
    wire [7:0] pe_unenc;
    priority_encoder #(.WIDTH(8), .LSB_HIGH_PRIORITY(0)) u_pe (
        .input_unencoded(pe_in), .output_valid(pe_val),
        .output_encoded(pe_enc), .output_unencoded(pe_unenc)
    );

    // 5. serv_bufreg (W=4)
    reg         br_clk = 0, br_c0 = 0, br_c1 = 0, br_cd = 0, br_en = 0, br_init = 0;
    reg         br_mdu = 0, br_r1e = 0, br_ime = 0, br_clr = 0, br_sop = 0, br_rsop = 0, br_ssig = 0;
    reg  [2:0]  br_shamt = 0;
    reg  [3:0]  br_rs1 = 0, br_imm = 0;
    wire [1:0]  br_lsb;
    wire [3:0]  br_q;
    wire [31:0] br_adr, br_ext;
    serv_bufreg #(.MDU(0), .W(4)) u_br (
        .i_clk(br_clk), .i_cnt0(br_c0), .i_cnt1(br_c1), .i_cnt_done(br_cd),
        .i_en(br_en), .i_init(br_init), .i_mdu_op(br_mdu), .o_lsb(br_lsb),
        .i_rs1_en(br_r1e), .i_imm_en(br_ime), .i_clr_lsb(br_clr),
        .i_shift_op(br_sop), .i_right_shift_op(br_rsop), .i_shamt(br_shamt), .i_sh_signed(br_ssig),
        .i_rs1(br_rs1), .i_imm(br_imm), .o_q(br_q), .o_dbus_adr(br_adr), .o_ext_rs1(br_ext)
    );

    // 6. axis_frame_len (DATA_WIDTH=32, KEEP_WIDTH=4, LEN_WIDTH=16)
    reg         fl_clk = 0, fl_rst = 1, fl_tval = 0, fl_trdy = 0, fl_tlast = 0;
    reg  [3:0]  fl_tkeep = 0;
    wire [15:0] fl_len;
    wire        fl_lval;
    axis_frame_len #(.DATA_WIDTH(32), .LEN_WIDTH(16)) u_fl (
        .clk(fl_clk), .rst(fl_rst), .monitor_axis_tkeep(fl_tkeep),
        .monitor_axis_tvalid(fl_tval), .monitor_axis_tready(fl_trdy), .monitor_axis_tlast(fl_tlast),
        .frame_len(fl_len), .frame_len_valid(fl_lval)
    );

    // 7 & 8. Loopback uart_tx -> uart_rx (DATA_WIDTH=8, prescale=1)
    reg        u_clk = 0, u_rst = 1, tx_tval = 0, rx_trdy = 0;
    reg  [7:0] tx_tdata = 8'hA5;
    wire       tx_trdy, uart_line, tx_busy, rx_busy, rx_ovr, rx_ferr, rx_tval;
    wire [7:0] rx_tdata;
    uart_tx #(.DATA_WIDTH(8)) u_tx (
        .clk(u_clk), .rst(u_rst), .s_axis_tdata(tx_tdata), .s_axis_tvalid(tx_tval),
        .s_axis_tready(tx_trdy), .txd(uart_line), .busy(tx_busy), .prescale(16'd1)
    );
    uart_rx #(.DATA_WIDTH(8)) u_rx (
        .clk(u_clk), .rst(u_rst), .m_axis_tdata(rx_tdata), .m_axis_tvalid(rx_tval),
        .m_axis_tready(rx_trdy), .rxd(uart_line), .busy(rx_busy),
        .overrun_error(rx_ovr), .frame_error(rx_ferr), .prescale(16'd1)
    );

    // 9. axis_crosspoint (4x4, DATA_WIDTH=8)
    reg         xp_clk = 0, xp_rst = 1;
    reg  [31:0] xp_sd = 0;
    reg  [3:0]  xp_sv = 0, xp_sl = 0, xp_su = 0;
    reg  [7:0]  xp_sel = 0;
    wire [31:0] xp_md, xp_mid, xp_mdst;
    wire [3:0]  xp_mk, xp_mv, xp_ml, xp_mu;
    axis_crosspoint #(.S_COUNT(4), .M_COUNT(4), .DATA_WIDTH(8)) u_xp (
        .clk(xp_clk), .rst(xp_rst),
        .s_axis_tdata(xp_sd), .s_axis_tkeep(4'b1111), .s_axis_tvalid(xp_sv),
        .s_axis_tlast(xp_sl), .s_axis_tid(32'd0), .s_axis_tdest(32'd0), .s_axis_tuser(xp_su),
        .m_axis_tdata(xp_md), .m_axis_tkeep(xp_mk), .m_axis_tvalid(xp_mv),
        .m_axis_tlast(xp_ml), .m_axis_tid(xp_mid), .m_axis_tdest(xp_mdst), .m_axis_tuser(xp_mu),
        .select(xp_sel)
    );

    // 10. serv_csr (W=1)
    reg  csr_clk = 0, csr_rst = 1, csr_trap = 0, csr_done = 0, csr_eop = 0, csr_ebrk = 0, csr_mret = 0;
    wire csr_irq, csr_in, csr_q;
    serv_csr #(.RESET_STRATEGY("MINI"), .W(1)) u_csr (
        .i_clk(csr_clk), .i_rst(csr_rst), .i_trig_irq(1'b0), .i_en(1'b0),
        .i_cnt0to3(1'b0), .i_cnt3(1'b0), .i_cnt7(1'b0), .i_cnt11(1'b0), .i_cnt12(1'b0),
        .i_cnt_done(csr_done), .i_mem_op(1'b0), .i_mtip(1'b0), .i_trap(csr_trap),
        .o_new_irq(csr_irq), .i_e_op(csr_eop), .i_ebreak(csr_ebrk), .i_mem_cmd(1'b0),
        .i_mstatus_en(1'b0), .i_mie_en(1'b1), .i_mcause_en(1'b1), .i_csr_source(2'b01),
        .i_mret(csr_mret), .i_csr_d_sel(1'b1), .i_rf_csr_out(1'b0),
        .o_csr_in(csr_in), .i_csr_imm(1'b0), .i_rs1(1'b0), .o_q(csr_q)
    );

    integer k;
    initial begin
        // [1] sync_reset check
        sr_rst = 1; #2; sr_clk = 1; #2; sr_clk = 0; // c0->c1 with rst=1
        sr_rst = 0; #2;
        if (sr_out !== 1'b1) err_cnt = err_cnt + 1;
        sr_clk = 1; #2; sr_clk = 0; #2; // edge 1 after deassert: still 1
        if (sr_out !== 1'b1) err_cnt = err_cnt + 1;
        sr_clk = 1; #2; sr_clk = 0; #2; // edge 2 after deassert: drops to 0
        if (sr_out !== 1'b0) err_cnt = err_cnt + 1;

        // [2] serv_aligner misaligned 0x1002 across 0xAABB_CCDD and 0x1122_3344
        al_rst = 1; #2; al_clk = 1; #2; al_clk = 0;
        al_rst = 0; al_adr = 32'h0000_1002; al_cyc = 1; al_wb_rdt = 32'hAABB_CCDD; al_wb_ack = 1; #2;
        if (al_wb_adr !== 32'h0000_1002 || al_ack !== 1'b0) err_cnt = err_cnt + 1;
        al_clk = 1; #2; al_clk = 0;
        al_wb_rdt = 32'h1122_3344; al_wb_ack = 1; #2;
        if (al_wb_adr !== 32'h0000_1006 || al_ack !== 1'b1 || al_rdt !== 32'h3344_AABB) err_cnt = err_cnt + 1;

        // [3] serv_alu W=4 subtract 5 - 9 (signed lt = 1, unsigned lt = 1)
        alu_en = 0; alu_sub = 1; #2; alu_clk = 1; #2; alu_clk = 0; // preload add_cy_r[0] <= i_sub = 1
        alu_en = 1; alu_cnt0 = 1; alu_sub = 1; alu_csig = 0; alu_ceq = 0; alu_sel = 3'b001; alu_rs1 = 4'd5; alu_opb = 4'd9; #2;
        if (alu_rd !== 4'hC || alu_cmp !== 1'b1) err_cnt = err_cnt + 1;

        // [4] priority_encoder WIDTH=8 input 8'b0010_1100 -> valid=1, enc=5, unenc=8'h20
        pe_in = 8'b0010_1100; #2;
        if (pe_val !== 1'b1 || pe_enc !== 3'd5 || pe_unenc !== 8'h20) err_cnt = err_cnt + 1;

        // [5] serv_bufreg W=4: 1 idle cycle (i_en=0) self-clears unreset c_r from 'bx via (x & 0 == 0), then shift 0xA, 0x5
        br_en = 0; #2; br_clk = 1; #2; br_clk = 0;
        br_en = 1; br_init = 1; br_r1e = 1; br_rs1 = 4'hA; #2; br_clk = 1; #2; br_clk = 0;
        br_rs1 = 4'h5; #2; br_clk = 1; #2; br_clk = 0; // data[31:24] = 8'h5A
        if (br_ext[31:24] !== 8'h5A || br_adr[1:0] !== 2'b00) begin $display("FAIL [5] br_ext=%h", br_ext); err_cnt = err_cnt + 1; end

        // [6] axis_frame_len: 4 bytes + 3 bytes (last) = 7 bytes
        fl_rst = 1; #2; fl_clk = 1; #2; fl_clk = 0;
        fl_rst = 0; fl_tval = 1; fl_trdy = 1; fl_tkeep = 4'b1111; fl_tlast = 0; #2; fl_clk = 1; #2; fl_clk = 0;
        fl_tkeep = 4'b0111; fl_tlast = 1; #2; fl_clk = 1; #2; fl_clk = 0; #2;
        if (fl_len !== 16'd7 || fl_lval !== 1'b1) err_cnt = err_cnt + 1;

        // [7 & 8] uart_tx -> uart_rx full 8N1 loopback of 8'hA5 at prescale=1
        u_rst = 1; #2; u_clk = 1; #2; u_clk = 0;
        u_rst = 0; tx_tdata = 8'hA5; tx_tval = 1; rx_trdy = 0;
        // Wait 1 idle cycle so tx asserts tready, then latch 8'hA5, then run 90 baud ticks
        #2; u_clk = 1; #2; u_clk = 0; // idle -> tready=1
        #2; u_clk = 1; #2; u_clk = 0; // handshake latches 8'hA5!
        tx_tval = 0;
        for (k = 0; k < 90; k = k + 1) begin
            #2; u_clk = 1; #2; u_clk = 0;
        end
        #2;
        if (rx_tval !== 1'b1 || rx_tdata !== 8'hA5 || rx_ferr !== 1'b0 || rx_ovr !== 1'b0) err_cnt = err_cnt + 1;

        // [9] axis_crosspoint: route {D3,D2,D1,D0} = 32'hCAFE_BABE with select = {2'd0, 2'd1, 2'd2, 2'd3} = 8'h1B
        xp_rst = 1; #2; xp_clk = 1; #2; xp_clk = 0;
        xp_rst = 0; xp_sd = 32'hCAFE_BABE; xp_sv = 4'b1011; xp_sl = 4'b0100; xp_su = 4'b1001; xp_sel = 8'b00_01_10_11;
        #2; xp_clk = 1; #2; xp_clk = 0; // stage 1
        #2; xp_clk = 1; #2; xp_clk = 0; // stage 2
        #2;
        if (xp_md !== 32'hBEBA_FECA) begin $display("FAIL [9] xp_md=%h", xp_md); err_cnt = err_cnt + 1; end

        // [10] serv_csr ECALL trap -> mcause = 11
        csr_rst = 1; #2; csr_clk = 1; #2; csr_clk = 0;
        csr_rst = 0; csr_trap = 1; csr_done = 1; csr_eop = 1; csr_ebrk = 0; #2; csr_clk = 1; #2; csr_clk = 0;
        csr_trap = 0; csr_done = 0;
        if (u_csr.mcause3_0 !== 4'd11 || u_csr.mcause31 !== 1'b0) begin $display("FAIL [10] mc30=%d mc31=%b", u_csr.mcause3_0, u_csr.mcause31); err_cnt = err_cnt + 1; end

        $display("GOLDEN_COSIM_DONE err_cnt=%0d rx_tval=%b rx_tdata=%h al_rdt=%h alu_rd=%h fl_len=%0d", err_cnt, rx_tval, rx_tdata, al_rdt, alu_rd, fl_len);
        $finish;
    end
endmodule
