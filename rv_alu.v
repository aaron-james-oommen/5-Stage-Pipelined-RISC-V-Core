//============================================================================
//  rv_alu : RV32I arithmetic / logic unit
//  alu_ctrl = {funct7[5], funct3} encoding
//============================================================================
`timescale 1ns/1ps
module rv_alu (
    input  wire [3:0]  alu_ctrl,
    input  wire [31:0] a,
    input  wire [31:0] b,
    output reg  [31:0] y
);
    localparam [3:0] ALU_ADD  = 4'b0000,
                     ALU_SUB  = 4'b1000,
                     ALU_SLL  = 4'b0001,
                     ALU_SLT  = 4'b0010,
                     ALU_SLTU = 4'b0011,
                     ALU_XOR  = 4'b0100,
                     ALU_SRL  = 4'b0101,
                     ALU_SRA  = 4'b1101,
                     ALU_OR   = 4'b0110,
                     ALU_AND  = 4'b0111;

    wire [4:0] shamt = b[4:0];

    always @(*) begin
        case (alu_ctrl)
            ALU_ADD  : y = a + b;
            ALU_SUB  : y = a - b;
            ALU_SLL  : y = a << shamt;
            ALU_SLT  : y = {31'd0, ($signed(a) < $signed(b))};
            ALU_SLTU : y = {31'd0, (a < b)};
            ALU_XOR  : y = a ^ b;
            ALU_SRL  : y = a >> shamt;
            ALU_SRA  : y = $signed(a) >>> shamt;
            ALU_OR   : y = a | b;
            ALU_AND  : y = a & b;
            default  : y = a + b;
        endcase
    end
endmodule
