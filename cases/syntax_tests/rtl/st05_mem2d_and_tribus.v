// Syntax Torture Module 05: 2D memory array (`reg [7:0] mem [0:3]`) and multi-driver tri-state bus (`tri` + `'bz` resolution)
module st05_mem2d_and_tribus (
    // [S1] Dual-read / single-write 2D RAM ports + dual tri-state bus driver ports
    input  wire       clk,
    input  wire       rst,
    input  wire       we,
    input  wire [1:0] waddr,
    input  wire [7:0] wdata,
    input  wire [1:0] raddr0,
    input  wire [1:0] raddr1,
    input  wire       oe_a,
    input  wire [7:0] drv_a,
    input  wire       oe_b,
    input  wire [7:0] drv_b,
    output wire [7:0] rdata0,
    output wire [7:0] rdata1,
    output wire [7:0] tri_bus_obs,
    output wire       tri_is_highz
);
    // [S2] Unpacked 2D register file declaration: 4 words x 8 bits
    reg [7:0] rf_mem [0:3];
    integer k;

    // [S3] Synchronous loop reset initialization and indexed memory write
    always @(posedge clk) begin
        if (rst) begin
            for (k = 0; k < 4; k = k + 1)
                rf_mem[k] <= 8'hA0 + k;
        end else if (we) begin
            rf_mem[waddr] <= wdata;
        end
    end

    // [S4] Asynchronous dual-port indexed memory reads
    assign rdata0 = rf_mem[raddr0];
    assign rdata1 = rf_mem[raddr1];

    // [S5] Multi-driver tri-state net (`tri [7:0]`) driven by two independent continuous assignments
    tri [7:0] shared_bus;
    assign shared_bus = oe_a ? drv_a : 8'bzzzz_zzzz;
    assign shared_bus = oe_b ? drv_b : 8'bzzzz_zzzz;

    // [S6] Tri-state bus observation and 4-state high-Z detection (`=== 8'bz`)
    assign tri_bus_obs  = shared_bus;
    assign tri_is_highz = (shared_bus === 8'bzzzz_zzzz);

endmodule
