//============================================================================
//  Small pipeline helper units
//    rv_branch_unit  : branch condition evaluation (EX stage)
//    rv_forward_unit : EX-stage operand forwarding select
//    rv_hazard_unit  : load-use stall detection (ID stage)
//    rv_lsu          : store alignment / byte enables and load extraction
//============================================================================
`timescale 1ns/1ps

//----------------------------------------------------------------------------
module rv_branch_unit (
    input  wire [2:0]  funct3,
    input  wire [31:0] a,
    input  wire [31:0] b,
    output reg         taken
);
    always @(*) begin
        case (funct3)
            3'b000 : taken = (a == b);                       // BEQ
            3'b001 : taken = (a != b);                       // BNE
            3'b100 : taken = ($signed(a) <  $signed(b));     // BLT
            3'b101 : taken = ($signed(a) >= $signed(b));     // BGE
            3'b110 : taken = (a <  b);                       // BLTU
            3'b111 : taken = (a >= b);                       // BGEU
            default: taken = 1'b0;
        endcase
    end
endmodule

//----------------------------------------------------------------------------
//  fwd = 2'b10 : from EX/MEM   2'b01 : from MEM/WB   2'b00 : register file
module rv_forward_unit (
    input  wire [4:0] idex_rs1,
    input  wire [4:0] idex_rs2,
    input  wire       exmem_reg_write,
    input  wire [4:0] exmem_rd,
    input  wire       memwb_reg_write,
    input  wire [4:0] memwb_rd,
    output reg  [1:0] fwd_a,
    output reg  [1:0] fwd_b
);
    always @(*) begin
        if (exmem_reg_write && (exmem_rd != 5'd0) && (exmem_rd == idex_rs1))
            fwd_a = 2'b10;
        else if (memwb_reg_write && (memwb_rd != 5'd0) && (memwb_rd == idex_rs1))
            fwd_a = 2'b01;
        else
            fwd_a = 2'b00;

        if (exmem_reg_write && (exmem_rd != 5'd0) && (exmem_rd == idex_rs2))
            fwd_b = 2'b10;
        else if (memwb_reg_write && (memwb_rd != 5'd0) && (memwb_rd == idex_rs2))
            fwd_b = 2'b01;
        else
            fwd_b = 2'b00;
    end
endmodule

//----------------------------------------------------------------------------
//  A load in EX whose destination is needed by the instruction in ID
//  -> hold PC and IF/ID for one cycle, insert a bubble into ID/EX.
module rv_hazard_unit (
    input  wire       idex_mem_read,
    input  wire [4:0] idex_rd,
    input  wire       ifid_valid,
    input  wire [4:0] ifid_rs1,
    input  wire [4:0] ifid_rs2,
    output wire       stall
);
    assign stall = ifid_valid && idex_mem_read && (idex_rd != 5'd0) &&
                   ((idex_rd == ifid_rs1) || (idex_rd == ifid_rs2));
endmodule

//----------------------------------------------------------------------------
module rv_lsu (
    input  wire [2:0]  funct3,
    input  wire [1:0]  addr_lo,
    input  wire [31:0] store_data,
    input  wire [31:0] mem_rdata,
    output reg  [31:0] wdata,
    output reg  [3:0]  wstrb,
    output reg  [31:0] load_data
);
    reg [7:0]  byte_sel;
    reg [15:0] half_sel;

    // store path
    always @(*) begin
        case (funct3[1:0])
            2'b00  : begin wdata = {4{store_data[7:0]}};  wstrb = 4'b0001 << addr_lo; end   // SB
            2'b01  : begin wdata = {2{store_data[15:0]}}; wstrb = addr_lo[1] ? 4'b1100 : 4'b0011; end // SH
            default: begin wdata = store_data;            wstrb = 4'b1111; end           // SW
        endcase
    end

    // load path
    always @(*) begin
        case (addr_lo)
            2'b00  : byte_sel = mem_rdata[7:0];
            2'b01  : byte_sel = mem_rdata[15:8];
            2'b10  : byte_sel = mem_rdata[23:16];
            default: byte_sel = mem_rdata[31:24];
        endcase
        half_sel = addr_lo[1] ? mem_rdata[31:16] : mem_rdata[15:0];

        case (funct3)
            3'b000 : load_data = {{24{byte_sel[7]}},  byte_sel};    // LB
            3'b001 : load_data = {{16{half_sel[15]}}, half_sel};    // LH
            3'b100 : load_data = {24'd0, byte_sel};                 // LBU
            3'b101 : load_data = {16'd0, half_sel};                 // LHU
            default: load_data = mem_rdata;                         // LW
        endcase
    end
endmodule
