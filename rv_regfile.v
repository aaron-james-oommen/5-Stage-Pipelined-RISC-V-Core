//============================================================================
//  rv_regfile : 32 x 32-bit register file, x0 hard-wired to zero
//  2 asynchronous read ports, 1 synchronous write port.
//  Write-first bypass: a register written in WB is seen by ID the same cycle.
//  Per-register write enables let Genus insert one clock gate per register.
//============================================================================
`timescale 1ns/1ps
module rv_regfile (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [4:0]  rs1,
    input  wire [4:0]  rs2,
    output wire [31:0] rd1,
    output wire [31:0] rd2,
    input  wire        we,
    input  wire [4:0]  rd,
    input  wire [31:0] wd
);
    reg [31:0] regs [1:31];
    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i = 1; i < 32; i = i + 1)
                regs[i] <= 32'd0;
        end else if (we && (rd != 5'd0)) begin
            regs[rd] <= wd;
        end
    end

    assign rd1 = (rs1 == 5'd0)               ? 32'd0 :
                 (we && (rd == rs1))         ? wd    : regs[rs1];
    assign rd2 = (rs2 == 5'd0)               ? 32'd0 :
                 (we && (rd == rs2))         ? wd    : regs[rs2];
endmodule
