//============================================================================
//  rv_decoder : RV32I main control + immediate generator
//============================================================================
`timescale 1ns/1ps
module rv_decoder (
    input  wire [31:0] instr,
    output reg         reg_write,
    output reg         mem_read,
    output reg         mem_write,
    output reg  [1:0]  src_a,      // 0 = rs1, 1 = pc, 2 = zero
    output reg         src_b,      // 0 = rs2, 1 = imm
    output reg  [3:0]  alu_ctrl,
    output reg         branch,
    output reg         jal,
    output reg         jalr,
    output reg         halt,       // ECALL / EBREAK
    output reg  [31:0] imm
);
    localparam [6:0] OP_LUI    = 7'b0110111,
                     OP_AUIPC  = 7'b0010111,
                     OP_JAL    = 7'b1101111,
                     OP_JALR   = 7'b1100111,
                     OP_BRANCH = 7'b1100011,
                     OP_LOAD   = 7'b0000011,
                     OP_STORE  = 7'b0100011,
                     OP_IMM    = 7'b0010011,
                     OP_REG    = 7'b0110011,
                     OP_FENCE  = 7'b0001111,
                     OP_SYSTEM = 7'b1110011;

    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];

    // immediates
    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'd0};
    wire [31:0] imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    always @(*) begin
        reg_write = 1'b0;  mem_read = 1'b0;  mem_write = 1'b0;
        src_a     = 2'd0;  src_b    = 1'b0;  alu_ctrl  = 4'b0000;
        branch    = 1'b0;  jal      = 1'b0;  jalr      = 1'b0;
        halt      = 1'b0;  imm      = 32'd0;

        case (opcode)
            OP_LUI    : begin reg_write = 1'b1; src_a = 2'd2; src_b = 1'b1; imm = imm_u; end
            OP_AUIPC  : begin reg_write = 1'b1; src_a = 2'd1; src_b = 1'b1; imm = imm_u; end
            OP_JAL    : begin reg_write = 1'b1; jal  = 1'b1; imm = imm_j; end
            OP_JALR   : begin reg_write = 1'b1; jalr = 1'b1; src_b = 1'b1; imm = imm_i; end
            OP_BRANCH : begin branch = 1'b1; imm = imm_b; end
            OP_LOAD   : begin reg_write = 1'b1; mem_read  = 1'b1; src_b = 1'b1; imm = imm_i; end
            OP_STORE  : begin mem_write = 1'b1; src_b = 1'b1; imm = imm_s; end
            OP_IMM    : begin
                            reg_write = 1'b1; src_b = 1'b1; imm = imm_i;
                            alu_ctrl  = {(funct3 == 3'b101) ? instr[30] : 1'b0, funct3};
                        end
            OP_REG    : begin reg_write = 1'b1; alu_ctrl = {instr[30], funct3}; end
            OP_FENCE  : begin end                               // no-op
            OP_SYSTEM : begin halt = 1'b1; end                  // ECALL / EBREAK
            default   : begin end                               // illegal -> no-op
        endcase
    end
endmodule
