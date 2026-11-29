//============================================================================
//  rv32i_core : 5-stage pipelined RISC-V RV32I processor
//
//    IF  -> ID  -> EX  -> MEM -> WB
//
//  * Full forwarding EX/MEM -> EX and MEM/WB -> EX, plus regfile write-first
//  * 1-cycle load-use stall
//  * Branches / JAL / JALR resolved in EX, 2-cycle flush on taken
//  * ECALL / EBREAK halt the core (halted = 1 once it reaches WB)
//  * Harvard memory interface: instruction port + data port, both with
//    combinational read (memories live outside the core)
//  * cycle / instret performance counters
//============================================================================
`timescale 1ns/1ps
module rv32i_core #(
    parameter [31:0] RESET_PC = 32'h0000_0000
)(
    input  wire        clk,
    input  wire        rst_n,
    // instruction memory
    output wire [31:0] imem_addr,
    input  wire [31:0] imem_rdata,
    // data memory
    output wire [31:0] dmem_addr,
    output wire [31:0] dmem_wdata,
    output wire [3:0]  dmem_wstrb,
    output wire        dmem_we,
    output wire        dmem_re,
    input  wire [31:0] dmem_rdata,
    // status
    output wire        halted,
    output reg  [31:0] cycle_count,
    output reg  [31:0] instret_count
);
    localparam [31:0] NOP = 32'h0000_0013;   // addi x0, x0, 0

    //========================================================================
    // Hazard / control wires
    //========================================================================
    wire        stall;          // load-use
    wire        ex_take;        // taken branch / jump in EX
    wire [31:0] ex_target;
    reg         halt_pending;   // ECALL/EBREAK seen in ID: stop fetching
    reg         halted_r;
    wire        id_halt_now;

    //========================================================================
    // IF stage
    //========================================================================
    reg  [31:0] pc;
    wire [31:0] pc_plus4 = pc + 32'd4;
    assign imem_addr = pc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            pc <= RESET_PC;
        else if (ex_take)
            pc <= ex_target;
        else if (stall || halt_pending || id_halt_now)
            pc <= pc;
        else
            pc <= pc_plus4;
    end

    // IF/ID pipeline register
    reg        ifid_valid;
    reg [31:0] ifid_pc;
    reg [31:0] ifid_instr;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ifid_valid <= 1'b0;
            ifid_pc    <= 32'd0;
            ifid_instr <= NOP;
        end else if (ex_take || halt_pending || id_halt_now) begin
            ifid_valid <= 1'b0;
            ifid_instr <= NOP;
        end else if (!stall) begin
            ifid_valid <= 1'b1;
            ifid_pc    <= pc;
            ifid_instr <= imem_rdata;
        end
    end

    //========================================================================
    // ID stage
    //========================================================================
    wire [4:0] id_rs1 = ifid_instr[19:15];
    wire [4:0] id_rs2 = ifid_instr[24:20];
    wire [4:0] id_rd  = ifid_instr[11:7];

    wire        dec_reg_write, dec_mem_read, dec_mem_write;
    wire [1:0]  dec_src_a;
    wire        dec_src_b;
    wire [3:0]  dec_alu_ctrl;
    wire        dec_branch, dec_jal, dec_jalr, dec_halt;
    wire [31:0] dec_imm;

    rv_decoder u_decoder (
        .instr     (ifid_instr),
        .reg_write (dec_reg_write),
        .mem_read  (dec_mem_read),
        .mem_write (dec_mem_write),
        .src_a     (dec_src_a),
        .src_b     (dec_src_b),
        .alu_ctrl  (dec_alu_ctrl),
        .branch    (dec_branch),
        .jal       (dec_jal),
        .jalr      (dec_jalr),
        .halt      (dec_halt),
        .imm       (dec_imm)
    );

    assign id_halt_now = ifid_valid && dec_halt && !ex_take;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            halt_pending <= 1'b0;
        else if (id_halt_now)
            halt_pending <= 1'b1;
    end

    // register file (write port driven from WB)
    wire        wb_we;
    wire [4:0]  wb_rd;
    wire [31:0] wb_data;
    wire [31:0] id_rs1_data, id_rs2_data;

    rv_regfile u_regfile (
        .clk (clk),  .rst_n (rst_n),
        .rs1 (id_rs1), .rs2 (id_rs2),
        .rd1 (id_rs1_data), .rd2 (id_rs2_data),
        .we  (wb_we), .rd (wb_rd), .wd (wb_data)
    );

    // ID/EX pipeline register
    reg        idex_valid;
    reg [31:0] idex_pc, idex_rs1_data, idex_rs2_data, idex_imm;
    reg [4:0]  idex_rs1, idex_rs2, idex_rd;
    reg [2:0]  idex_funct3;
    reg        idex_reg_write, idex_mem_read, idex_mem_write;
    reg [1:0]  idex_src_a;
    reg        idex_src_b;
    reg [3:0]  idex_alu_ctrl;
    reg        idex_branch, idex_jal, idex_jalr, idex_halt;

    wire idex_bubble = ex_take || stall || !ifid_valid;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            idex_valid     <= 1'b0;
            idex_pc        <= 32'd0;  idex_rs1_data <= 32'd0;
            idex_rs2_data  <= 32'd0;  idex_imm      <= 32'd0;
            idex_rs1       <= 5'd0;   idex_rs2      <= 5'd0;   idex_rd <= 5'd0;
            idex_funct3    <= 3'd0;
            idex_reg_write <= 1'b0;   idex_mem_read <= 1'b0;   idex_mem_write <= 1'b0;
            idex_src_a     <= 2'd0;   idex_src_b    <= 1'b0;   idex_alu_ctrl  <= 4'd0;
            idex_branch    <= 1'b0;   idex_jal      <= 1'b0;   idex_jalr      <= 1'b0;
            idex_halt      <= 1'b0;
        end else if (idex_bubble) begin
            idex_valid     <= 1'b0;
            idex_reg_write <= 1'b0;   idex_mem_read <= 1'b0;   idex_mem_write <= 1'b0;
            idex_branch    <= 1'b0;   idex_jal      <= 1'b0;   idex_jalr      <= 1'b0;
            idex_halt      <= 1'b0;
            idex_rd        <= 5'd0;
        end else begin
            idex_valid     <= 1'b1;
            idex_pc        <= ifid_pc;
            idex_rs1_data  <= id_rs1_data;
            idex_rs2_data  <= id_rs2_data;
            idex_imm       <= dec_imm;
            idex_rs1       <= id_rs1;
            idex_rs2       <= id_rs2;
            idex_rd        <= id_rd;
            idex_funct3    <= ifid_instr[14:12];
            idex_reg_write <= dec_reg_write;
            idex_mem_read  <= dec_mem_read;
            idex_mem_write <= dec_mem_write;
            idex_src_a     <= dec_src_a;
            idex_src_b     <= dec_src_b;
            idex_alu_ctrl  <= dec_alu_ctrl;
            idex_branch    <= dec_branch;
            idex_jal       <= dec_jal;
            idex_jalr      <= dec_jalr;
            idex_halt      <= dec_halt;
        end
    end

    rv_hazard_unit u_hazard (
        .idex_mem_read (idex_mem_read),
        .idex_rd       (idex_rd),
        .ifid_valid    (ifid_valid),
        .ifid_rs1      (id_rs1),
        .ifid_rs2      (id_rs2),
        .stall         (stall)
    );

    //========================================================================
    // EX stage
    //========================================================================
    reg  [31:0] exmem_result;
    reg  [31:0] memwb_data;
    reg         exmem_reg_write, memwb_reg_write;
    reg  [4:0]  exmem_rd, memwb_rd;

    wire [1:0] fwd_a, fwd_b;

    rv_forward_unit u_forward (
        .idex_rs1        (idex_rs1),
        .idex_rs2        (idex_rs2),
        .exmem_reg_write (exmem_reg_write),
        .exmem_rd        (exmem_rd),
        .memwb_reg_write (memwb_reg_write),
        .memwb_rd        (memwb_rd),
        .fwd_a           (fwd_a),
        .fwd_b           (fwd_b)
    );

    wire [31:0] ex_rs1 = (fwd_a == 2'b10) ? exmem_result :
                         (fwd_a == 2'b01) ? memwb_data   : idex_rs1_data;
    wire [31:0] ex_rs2 = (fwd_b == 2'b10) ? exmem_result :
                         (fwd_b == 2'b01) ? memwb_data   : idex_rs2_data;

    wire [31:0] alu_a = (idex_src_a == 2'd1) ? idex_pc :
                        (idex_src_a == 2'd2) ? 32'd0   : ex_rs1;
    wire [31:0] alu_b = idex_src_b ? idex_imm : ex_rs2;
    wire [31:0] alu_y;

    rv_alu u_alu (
        .alu_ctrl (idex_alu_ctrl),
        .a        (alu_a),
        .b        (alu_b),
        .y        (alu_y)
    );

    wire br_taken;
    rv_branch_unit u_branch (
        .funct3 (idex_funct3),
        .a      (ex_rs1),
        .b      (ex_rs2),
        .taken  (br_taken)
    );

    wire [31:0] ex_pc_plus4 = idex_pc + 32'd4;
    wire [31:0] jalr_sum    = ex_rs1 + idex_imm;

    assign ex_take   = idex_valid && ((idex_branch && br_taken) || idex_jal || idex_jalr);
    assign ex_target = idex_jalr ? {jalr_sum[31:1], 1'b0} : (idex_pc + idex_imm);

    wire [31:0] ex_result = (idex_jal || idex_jalr) ? ex_pc_plus4 : alu_y;

    // EX/MEM pipeline register
    reg        exmem_valid;
    reg [31:0] exmem_store_data;
    reg [2:0]  exmem_funct3;
    reg        exmem_mem_read, exmem_mem_write, exmem_halt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            exmem_valid      <= 1'b0;
            exmem_result     <= 32'd0;
            exmem_store_data <= 32'd0;
            exmem_rd         <= 5'd0;
            exmem_funct3     <= 3'd0;
            exmem_reg_write  <= 1'b0;
            exmem_mem_read   <= 1'b0;
            exmem_mem_write  <= 1'b0;
            exmem_halt       <= 1'b0;
        end else begin
            exmem_valid      <= idex_valid;
            exmem_result     <= ex_result;
            exmem_store_data <= ex_rs2;
            exmem_rd         <= idex_rd;
            exmem_funct3     <= idex_funct3;
            exmem_reg_write  <= idex_reg_write;
            exmem_mem_read   <= idex_mem_read;
            exmem_mem_write  <= idex_mem_write;
            exmem_halt       <= idex_halt;
        end
    end

    //========================================================================
    // MEM stage
    //========================================================================
    wire [31:0] lsu_load_data;

    rv_lsu u_lsu (
        .funct3     (exmem_funct3),
        .addr_lo    (exmem_result[1:0]),
        .store_data (exmem_store_data),
        .mem_rdata  (dmem_rdata),
        .wdata      (dmem_wdata),
        .wstrb      (dmem_wstrb),
        .load_data  (lsu_load_data)
    );

    assign dmem_addr = exmem_result;
    assign dmem_we   = exmem_mem_write;
    assign dmem_re   = exmem_mem_read;

    wire [31:0] mem_wb_value = exmem_mem_read ? lsu_load_data : exmem_result;

    // MEM/WB pipeline register
    reg memwb_valid, memwb_halt;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            memwb_valid     <= 1'b0;
            memwb_data      <= 32'd0;
            memwb_rd        <= 5'd0;
            memwb_reg_write <= 1'b0;
            memwb_halt      <= 1'b0;
        end else begin
            memwb_valid     <= exmem_valid;
            memwb_data      <= mem_wb_value;
            memwb_rd        <= exmem_rd;
            memwb_reg_write <= exmem_reg_write;
            memwb_halt      <= exmem_halt;
        end
    end

    //========================================================================
    // WB stage
    //========================================================================
    assign wb_we   = memwb_reg_write;
    assign wb_rd   = memwb_rd;
    assign wb_data = memwb_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            halted_r <= 1'b0;
        else if (memwb_valid && memwb_halt)
            halted_r <= 1'b1;
    end
    assign halted = halted_r;

    //========================================================================
    // Performance counters
    //========================================================================
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_count   <= 32'd0;
            instret_count <= 32'd0;
        end else if (!halted_r) begin
            cycle_count <= cycle_count + 32'd1;
            if (memwb_valid)
                instret_count <= instret_count + 32'd1;
        end
    end
endmodule
