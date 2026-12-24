`timescale 1ns/1ps

// NS02: Vendor-style simulation-only LUT IP using `initial`, `$readmemh`, `$readmemb`, `specify`, and `$write/$display`
module ns02_sim_only_lut_ip (
    input  wire       clk,
    input  wire       rd_en,
    input  wire [2:0] rd_addr,
    output reg  [7:0] boot_tag,
    output wire [7:0] comb_preview,
    output reg  [7:0] rd_data
);
    reg [7:0] rom_mem  [0:7];
    reg [7:0] mask_mem [0:7];

    // [I1] Non-synthesizable initial block + memory file loaders
    initial begin
        boot_tag = 8'ha5;
        $readmemh("cases/syntax_tests/rtl/lut_rom.hex",  rom_mem);
        $readmemb("cases/syntax_tests/rtl/lut_mask.bin", mask_mem);
    end

    // [C1] Combinational masked lookup
    assign comb_preview = rom_mem[rd_addr] ^ mask_mem[rd_addr];

    // [P1] Non-synthesizable specify path-delay block
    specify
        (rd_addr *> comb_preview) = 2;
    endspecify

    // [S1] Registered read port with X-hazard warning print
    always @(posedge clk) begin
        if (rd_en) begin
            rd_data <= #1 comb_preview;
            if ((^comb_preview) === 1'bx) begin
                $write("[NS02 WARN] addr=%0d ", rd_addr);
                $display("yielded X data=%h (bin=%b)", comb_preview, comb_preview);
            end
        end
    end
endmodule
