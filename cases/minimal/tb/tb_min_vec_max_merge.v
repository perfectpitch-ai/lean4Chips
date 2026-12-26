// Self-checking finite-vector Verilog-2005 testbench for `min_vec_max_merge`.
// Exercises non-synthesizable constructs supported by `Verilog05.SysTasks` & `Verilog05.NonSynth`:
//   `timescale, `initial`, `forever #5 clk = ~clk`, `$dumpfile`/`$dumpvars`, `$readmemh` (with 4-state 'bx),
//   behavioral `task` with `@(posedge clk)`, `$time`, `$display` (%0d, %h), 4-state `!==`, `$stop`,
//   `force` / `release` net override, and `$finish`.
`timescale 1ns/1ps
`default_nettype none

module tb_min_vec_max_merge;

    // [Params] Match default DUT configuration (4 lanes x 8-bit unsigned elements = 32-bit bus)
    parameter N            = 4;
    parameter ELEM_W       = 8;
    localparam TOTAL_W     = N * ELEM_W;
    localparam NUM_ROM_VEC = 6;

    // [TB Signals] Clock, stimulus registers, and DUT output wire
    reg                clk;
    reg  [TOTAL_W-1:0] v1;
    reg  [TOTAL_W-1:0] v2;
    wire [TOTAL_W-1:0] v3;

    // [TB Memory & Counters] 96-bit packed vector table {v1, v2, exp_v3} loaded via $readmemh
    reg  [3*TOTAL_W-1:0] vec_rom [0:NUM_ROM_VEC-1];
    integer              idx;
    integer              err_cnt;

    // [DUT Instantiation]
    min_vec_max_merge #(
        .N(N),
        .ELEM_W(ELEM_W)
    ) u_dut (
        .v1(v1),
        .v2(v2),
        .v3(v3)
    );

    // [NonSynth Clock Gen] 10ns period (posedge at t = 5, 15, 25, ...)
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // [NonSynth Verification Task] Drive stimulus, sample on posedge clk, and 4-state check via !==
    task run_and_check;
        input integer          step_id;
        input [TOTAL_W-1:0]    in_v1;
        input [TOTAL_W-1:0]    in_v2;
        input [TOTAL_W-1:0]    exp_v3;
        begin
            v1 = in_v1;
            v2 = in_v2;
            @(posedge clk);
            $display("[t=%0d] step#%0d | v1=%h v2=%h -> v3=%h (exp=%h)",
                     $time, step_id, v1, v2, v3, exp_v3);
            if (v3 !== exp_v3) begin
                $display("ERROR: mismatch at step#%0d (got=%h, exp=%h)", step_id, v3, exp_v3);
                err_cnt = err_cnt + 1;
                $stop;
            end
            #5;
        end
    endtask

    // [NonSynth Main Stimulus] $readmemh table sweep + force/release fault-injection check
    initial begin
        $dumpfile("/tmp/tb_min_vec_max_merge.vcd");
        $dumpvars(0, tb_min_vec_max_merge);
        $readmemh("cases/minimal/tb/min_vec_max_merge_vecs.hex", vec_rom);

        err_cnt = 0;
        v1      = {TOTAL_W{1'b0}};
        v2      = {TOTAL_W{1'b0}};

        // Phase 1 (steps 0..5): Replay 6 directed & 4-state vectors from hex ROM
        for (idx = 0; idx < NUM_ROM_VEC; idx = idx + 1) begin
            run_and_check(
                idx,
                vec_rom[idx][3*TOTAL_W-1 : 2*TOTAL_W],
                vec_rom[idx][2*TOTAL_W-1 : TOTAL_W],
                vec_rom[idx][TOTAL_W-1   : 0]
            );
        end

        // Phase 2 (step 6): Fault injection via `force` overriding DUT output wire v3
        force v3 = 32'hdead_beef;
        run_and_check(6, 32'h1122_3344, 32'h5566_7788, 32'hdead_beef);

        // Phase 3 (step 7): `release` wire v3 and verify immediate DUT recovery
        release v3;
        run_and_check(7, 32'h1122_3344, 32'h5566_7788, 32'h5566_7788);

        $display("PASS: all 8 finite-vector checks passed (err_cnt=%0d).", err_cnt);
        $finish;
    end

endmodule

`resetall
