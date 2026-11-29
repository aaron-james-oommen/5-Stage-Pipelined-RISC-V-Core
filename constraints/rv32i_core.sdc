#=============================================================================
#  SDC constraints : rv32i_core (5-stage RV32I pipeline)
#  Target clock    : 3.0 ns (333 MHz).  Sweep 4 / 3 / 2.5 / 2 ns for the report.
#=============================================================================

# ---------------- Clock ----------------
create_clock -name clk -period 3.0 -waveform {0 1.5} [get_ports "clk"]
set_clock_transition -rise 0.1 [get_clocks "clk"]
set_clock_transition -fall 0.1 [get_clocks "clk"]
set_clock_uncertainty 0.05 [get_clocks "clk"]

# ---------------- Memory interface (20% of the period each side) ----------------
set_input_delay  -max 0.6 -clock [get_clocks "clk"] [get_ports "imem_rdata*"]
set_input_delay  -max 0.6 -clock [get_clocks "clk"] [get_ports "dmem_rdata*"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "imem_addr*"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "dmem_addr*"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "dmem_wdata*"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "dmem_wstrb*"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "dmem_we"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "dmem_re"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "halted"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "cycle_count*"]
set_output_delay -max 0.6 -clock [get_clocks "clk"] [get_ports "instret_count*"]

# ---------------- Load / exceptions ----------------
set_load 0.01 [all_outputs]
set_false_path -from [get_ports "rst_n"]
