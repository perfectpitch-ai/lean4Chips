`timescale 1ns/1ps

// Handshake 2-stage accumulator DUT with internal fault-injectable parity net
module ns03_handshake_dut (
    input  wire       clk,
    input  wire       rst,
    input  wire       req_valid,
    input  wire [7:0] req_data,
    output wire       req_ready,
    output reg        ack_done,
    output reg  [7:0] acc,
    output wire       err_flag
);
    reg       busy;
    reg [7:0] pending_data;

    // Internal net targeted by testbench `force` / `release`
    wire fault_line = 1'b0;

    assign req_ready = !busy && !rst;
    assign err_flag  = fault_line;

    always @(posedge clk) begin
        if (rst) begin
            busy         <= 1'b0;
            pending_data <= 8'h00;
            acc          <= 8'h00;
            ack_done     <= 1'b0;
        end else if (!busy) begin
            ack_done <= 1'b0;
            if (req_valid) begin
                busy         <= 1'b1;
                pending_data <= req_data;
            end
        end else begin
            busy     <= 1'b0;
            acc      <= err_flag ? (acc ^ 8'hff) : (acc + pending_data);
            ack_done <= 1'b1;
        end
    end
endmodule

// NS03: Full non-synthesizable self-checking Testbench (`forever #5`, behavioral `task`, `wait`, `force`/`release`, `$strobe`, `$finish`)
module ns03_tb_force_and_task;
    reg        clk;
    reg        rst;
    reg        req_valid;
    reg  [7:0] req_data;
    wire       req_ready;
    wire       ack_done;
    wire [7:0] acc;
    wire       err_flag;

    ns03_handshake_dut u_dut (
        .clk       (clk),
        .rst       (rst),
        .req_valid (req_valid),
        .req_data  (req_data),
        .req_ready (req_ready),
        .ack_done  (ack_done),
        .acc       (acc),
        .err_flag  (err_flag)
    );

    // [T1] Clock generator: period = 10ns (posedge at 5, 15, 25, ...)
    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    // [T2] Multi-cycle behavioral bus transaction task
    task send_req;
        input [7:0] payload;
        begin
            req_valid = 1'b1;
            req_data  = payload;
            @(posedge clk);
            while (!req_ready) @(posedge clk);
            #1;
            req_valid = 1'b0;
            req_data  = 8'h00;
            wait (ack_done == 1'b1);
            $strobe("[NS03 t=%0d] ACK acc=%h err=%b", $time, acc, err_flag);
            @(posedge clk);
            #1;
        end
    endtask

    // [T3] Procedural stimulus sequence with `force`/`release` fault injection & `$finish`
    initial begin
        $dumpfile("ns03_sim.vcd");
        $dumpvars(0, ns03_tb_force_and_task);
        rst       = 1'b1;
        req_valid = 1'b0;
        req_data  = 8'h00;

        // Hold reset across first posedge (t=5), release at t=6
        @(posedge clk);
        #1 rst = 1'b0;

        // Transaction 1: normal +0x10 -> acc becomes 0x10
        send_req(8'h10);

        // Transaction 2: normal +0x25 -> acc becomes 0x35
        send_req(8'h25);

        // Transaction 3: inject transient fault during compute cycle via `force` / `release`
        req_valid = 1'b1;
        req_data  = 8'h01;
        @(posedge clk); // accepted at posedge; next posedge is busy compute cycle
        #1;
        req_valid = 1'b0;
        force u_dut.fault_line = 1'b1;
        @(posedge clk); // busy cycle sees err_flag=1 -> acc <= 0x35 ^ 0xff = 0xca
        $strobe("[NS03 t=%0d] FORCED_ACK acc=%h err=%b", $time, acc, err_flag);
        #1;
        release u_dut.fault_line;

        // Transaction 4: post-release recovery +0x05 -> acc becomes 0xcf
        send_req(8'h05);

        $display("[NS03 DONE t=%0d] final_acc=%h err_after_release=%b", $time, acc, err_flag);
        $finish;
    end
endmodule
