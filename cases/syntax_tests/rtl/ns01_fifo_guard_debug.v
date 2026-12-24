`timescale 1ns/1ps
`define DLY 1

// NS01: FIFO counter controller with NBA `#1` unit delays and macro-guarded debug/stop code
module ns01_fifo_guard_debug (
    input  wire       clk,
    input  wire       rst,
    input  wire       push,
    input  wire       pop,
    input  wire [7:0] din,
    output wire       full,
    output wire       empty,
    output reg  [2:0] count,
    output reg  [7:0] last_push
);
    localparam DEPTH = 3'd4;

    // [C1] Combinational status & legal transfer qualifiers
    assign full  = (count == DEPTH);
    assign empty = (count == 3'd0);

    wire do_push = push && (!full || pop);
    wire do_pop  = pop  && !empty;

    // [C2] Protocol violation detectors (active only outside reset)
    wire overflow_err  = !rst && push && full && !pop;
    wire underflow_err = !rst && pop  && empty;

    wire [2:0] next_count =
        ({do_push, do_pop} == 2'b10) ? (count + 3'd1) :
        ({do_push, do_pop} == 2'b01) ? (count - 3'd1) :
                                       count;

    // [S1] Synchronous state update with non-synthesizable `#DLY` waveform unit delay
    always @(posedge clk) begin
        if (rst) begin
            count     <= #`DLY 3'd0;
            last_push <= #`DLY 8'h00;
        end else begin
            count <= #`DLY next_count;
            if (do_push)
                last_push <= #`DLY din;
        end

`ifdef ENABLE_DEBUG
        // [D1] Non-synthesizable debug logging & fatal assertion traps
        if (!rst && do_push) begin
            $display("[NS01 t=%0d] PUSH din=%h next_cnt=%0d", $time, din, next_count);
        end
        if (overflow_err) begin
            $display("[NS01 t=%0d] FATAL: FIFO_OVERFLOW cnt=%0d din=%h", $time, count, din);
            $stop;
        end
        if (underflow_err) begin
            $display("[NS01 t=%0d] FATAL: FIFO_UNDERFLOW", $time);
            $stop;
        end
`endif
    end
endmodule
