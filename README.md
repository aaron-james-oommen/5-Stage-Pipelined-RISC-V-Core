# RV32I 5-Stage Pipelined RISC-V Core: RTL to GDSII (Cadence, gpdk045)

## Folder layout
```
riscv/
├── rtl/
│   ├── rv32i_core.v      # top: IF/ID/EX/MEM/WB pipeline, PC, pipeline registers, counters
│   ├── rv_decoder.v      # main control + immediate generator
│   ├── rv_alu.v          # ALU (10 operations)
│   ├── rv_regfile.v      # 32x32 register file, 2R/1W, write-first bypass
│   └── rv_units.v        # branch unit, forwarding unit, hazard unit, load/store unit
├── tb/tb_rv32i_core.v    # testbench: 16 KiB memory, runs a program until EBREAK
├── sw/
│   ├── tests/*.s         # alu, mem, branch, hazard, fib, sort test programs
│   ├── hex/*.hex         # pre-assembled programs (ready for $readmemh)
│   ├── rvasm.py          # RV32I assembler (no GCC toolchain needed)
│   ├── rviss.py          # golden reference model of the ISA
│   └── run_tests.py      # runs every test on RTL + golden model and compares
├── sim/run_xrun.sh       # Xcelium / SimVision run script
├── constraints/rv32i_core.sdc
└── scripts/
    ├── run.tcl           # Genus synthesis (clock gating on/off switch)
    ├── rv32i_core.globals
    ├── mmmc.tcl
    └── run_innovus.tcl   # full Innovus flow, snapshots to ../screens
```

## Microarchitecture
| Stage | Work done |
|---|---|
| IF | PC register, instruction fetch, PC+4 / branch target / stall select |
| ID | Decode, immediate generation, register file read, load-use hazard detection |
| EX | Forwarding muxes, ALU, branch compare, branch/JAL/JALR target, taken-branch flush |
| MEM | Data memory access, store byte-enables, load sign/zero extension |
| WB | Register file write (write-first, so ID sees it the same cycle) |

* Forwarding: EX/MEM → EX and MEM/WB → EX for both operands (newest value wins)
* Load-use: 1-cycle stall, then MEM/WB forwarding
* Control hazards: branches and jumps resolve in EX, so 2 instructions are flushed on a taken branch
* ISA: full RV32I except CSRs; FENCE is a no-op; ECALL/EBREAK halt the core
* Memory interface: separate instruction and data ports (Harvard) with combinational read; memories sit outside the core

## Step 1: Simulation
With Xcelium (lab):
```
cd sim
./run_xrun.sh fib          # batch: prints cycles, instructions, CPI
./run_xrun.sh sort gui     # SimVision waveforms
```
Tests available: `alu mem branch hazard fib sort`.

Full regression against the golden model (needs Python 3 + Icarus Verilog):
```
cd sw
python3 run_tests.py --random 50
```

Verified results:

| Test | Instructions | Cycles | CPI |
|---|---|---|---|
| alu | 53 | 57 | 1.075 |
| mem | 43 | 48 | 1.116 |
| branch | 61 | 103 | 1.689 |
| hazard | 38 | 51 | 1.342 |
| fib | 173 | 223 | 1.289 |
| sort (bubble sort, 16 words) | 1087 | 1607 | 1.478 |
| 50 random programs (300 instructions each) | match golden model | | |

Cycle counts include the 4-cycle pipeline fill.

## Step 2: Synthesis (Genus)
```
cd scripts
genus -f run.tcl -log ../logs/genus.log
```
Reports go to `reports/cg_on/`. To compare low power, set `ENABLE_CG 0` at the top of
`run.tcl`, run again (reports go to `reports/cg_off/`), then compare `power.rpt` and
`clock_gating.rpt`. Run the clock-gated version last, because Innovus uses the netlist from
the most recent run.

Clock target is 3.0 ns (333 MHz) in `constraints/rv32i_core.sdc`. If slack is very
positive, try 2.5 ns; if negative, try 4 ns.

## Step 3: Physical design (Innovus)
```
cd scripts
innovus -files run_innovus.tcl -log ../logs/innovus
```
The script runs these steps: import → floorplan → power plan → placement → CTS → routing →
fillers → DRC / connectivity / antenna → reports → GDSII. Layout snapshots are saved
to `screens/`.
