//============================================================================
//  tb_rv32i_core : testbench for the 5-stage RV32I pipeline
//
//  * 16 KiB unified memory, loaded from a hex file (+HEX=prog.hex)
//    - instruction port: combinational read
//    - data port       : combinational read, byte-enable synchronous write
//  * Runs until the core halts (ECALL/EBREAK reaches WB) or times out
//  * Dumps x1..x31 and the signature region 0x2000..0x20FC to +OUT=file,
//    which run_tests.py compares against the Python golden model
//============================================================================
`timescale 1ns/1ps

module tb_rv32i_core;
    localparam MEM_WORDS = 4096;
    localparam SIG_BASE  = 32'h0000_2000;
    localparam SIG_WORDS = 64;
    localparam TIMEOUT   = 200000;

    reg clk = 1'b0, rst_n = 1'b0;
    always #5 clk = ~clk;                  // 100 MHz in simulation

    wire [31:0] imem_addr, imem_rdata;
    wire [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    wire [3:0]  dmem_wstrb;
    wire        dmem_we, dmem_re, halted;
    wire [31:0] cycle_count, instret_count;

    reg [31:0] mem [0:MEM_WORDS-1];

    rv32i_core dut (
        .clk (clk), .rst_n (rst_n),
        .imem_addr (imem_addr), .imem_rdata (imem_rdata),
        .dmem_addr (dmem_addr), .dmem_wdata (dmem_wdata),
        .dmem_wstrb (dmem_wstrb), .dmem_we (dmem_we), .dmem_re (dmem_re),
        .dmem_rdata (dmem_rdata),
        .halted (halted), .cycle_count (cycle_count), .instret_count (instret_count)
    );

    assign imem_rdata = mem[imem_addr[13:2]];
    assign dmem_rdata = mem[dmem_addr[13:2]];

    always @(posedge clk) begin
        if (dmem_we) begin
            if (dmem_wstrb[0]) mem[dmem_addr[13:2]][7:0]   <= dmem_wdata[7:0];
            if (dmem_wstrb[1]) mem[dmem_addr[13:2]][15:8]  <= dmem_wdata[15:8];
            if (dmem_wstrb[2]) mem[dmem_addr[13:2]][23:16] <= dmem_wdata[23:16];
            if (dmem_wstrb[3]) mem[dmem_addr[13:2]][31:24] <= dmem_wdata[31:24];
        end
    end

    reg [1023:0] hexfile, outfile;
    integer i, fd, cycles;

    initial begin
        if (!$value$plusargs("HEX=%s", hexfile)) hexfile = "prog.hex";
        if (!$value$plusargs("OUT=%s", outfile)) outfile = "rtl_state.txt";
        for (i = 0; i < MEM_WORDS; i = i + 1) mem[i] = 32'd0;
        $readmemh(hexfile, mem);

        if ($test$plusargs("VCD")) begin
            $dumpfile("rv32i_core.vcd");
            $dumpvars(0, tb_rv32i_core);
        end

        repeat (3) @(posedge clk);
        rst_n = 1'b1;

        cycles = 0;
        while (!halted && cycles < TIMEOUT) begin
            @(posedge clk);
            cycles = cycles + 1;
        end
        repeat (2) @(posedge clk);

        if (!halted) begin
            $display("TIMEOUT: core did not halt after %0d cycles (pc=%08h)", TIMEOUT, imem_addr);
        end else begin
            $display("HALTED: cycles=%0d instret=%0d CPI=%0d.%03d",
                     cycle_count, instret_count,
                     cycle_count / instret_count,
                     ((cycle_count % instret_count) * 1000) / instret_count);
        end

        fd = $fopen(outfile, "w");
        for (i = 1; i < 32; i = i + 1)
            $fwrite(fd, "x%0d %08h\n", i, dut.u_regfile.regs[i]);
        for (i = 0; i < SIG_WORDS; i = i + 1)
            $fwrite(fd, "m%08h %08h\n", SIG_BASE + 4*i, mem[(SIG_BASE >> 2) + i]);
        $fwrite(fd, "cycles %0d\ninstret %0d\nhalted %0d\n", cycle_count, instret_count, halted);
        $fclose(fd);
        $finish;
    end
endmodule
