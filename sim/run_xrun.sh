#!/bin/bash
# Run one test program on the RTL with Cadence Xcelium.
#   ./run_xrun.sh fib          -> batch run, prints cycles / CPI
#   ./run_xrun.sh fib gui      -> opens SimVision with waveforms
TEST=${1:-fib}
RTL="../rtl/rv_alu.v ../rtl/rv_regfile.v ../rtl/rv_decoder.v ../rtl/rv_units.v ../rtl/rv32i_core.v"
if [ "$2" == "gui" ]; then
  xrun -access +rwc -gui ../tb/tb_rv32i_core.v $RTL +HEX=../sw/hex/$TEST.hex +OUT=$TEST.rtl.txt
else
  xrun -access +rwc ../tb/tb_rv32i_core.v $RTL +HEX=../sw/hex/$TEST.hex +OUT=$TEST.rtl.txt
fi
echo "Final registers and signature written to sim/$TEST.rtl.txt"
