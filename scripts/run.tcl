#=============================================================================
#  run.tcl  -  Cadence Genus synthesis flow for the RV32I 5-stage core
#  Design   :  rv32i_core
#  Library  :  gpdk045, slow corner
#
#  Run (from riscv/scripts):
#     genus -f run.tcl -log ../logs/genus.log
#
#  Low-power option: set ENABLE_CG to 1 to let Genus insert clock gates
#  (one per register-file register and per enabled pipeline register).
#  Run once with 0 and once with 1 and compare the power reports.
#=============================================================================

#------------------------------------------------------------------------------
# 0. Settings
#------------------------------------------------------------------------------
set DESIGN    rv32i_core
set ENABLE_CG 1
set RTL_FILES [list ../rtl/rv_alu.v ../rtl/rv_regfile.v ../rtl/rv_decoder.v \
                    ../rtl/rv_units.v ../rtl/rv32i_core.v]
set SDC_FILE  ../constraints/rv32i_core.sdc
set OUT_DIR   ../outputs
set RPT_DIR   [expr {$ENABLE_CG ? "../reports/cg_on" : "../reports/cg_off"}]

file mkdir $OUT_DIR $RPT_DIR ../logs

#------------------------------------------------------------------------------
# 1. Library setup
#------------------------------------------------------------------------------
puts "\n========== 1. LIBRARY SETUP =========="
set_db init_lib_search_path /home/install/FOUNDRY/digital/45nm/LIBS/lib/max
set_db lef_library          /home/install/FOUNDRY/digital/45nm/LIBS/lef/gsclib045.fixed.lef
set_db library              slow.lib
set_db information_level    7

#------------------------------------------------------------------------------
# 2. Read and elaborate RTL
#------------------------------------------------------------------------------
puts "\n========== 2. READ & ELABORATE RTL =========="
read_hdl  $RTL_FILES
elaborate $DESIGN
check_design -unresolved
check_design -all > $RPT_DIR/check_design.rpt

#------------------------------------------------------------------------------
# 3. Constraints
#------------------------------------------------------------------------------
puts "\n========== 3. READ SDC =========="
read_sdc $SDC_FILE
report_timing -lint > $RPT_DIR/timing_lint.rpt

#------------------------------------------------------------------------------
# 4. Low-power: clock gating
#------------------------------------------------------------------------------
if {$ENABLE_CG} {
    puts "\n========== 4. CLOCK GATING ENABLED =========="
    set_db lp_insert_clock_gating true
    set_db lp_clock_gating_min_flops 4
} else {
    puts "\n========== 4. CLOCK GATING DISABLED =========="
    set_db lp_insert_clock_gating false
}

#------------------------------------------------------------------------------
# 5. Synthesis
#------------------------------------------------------------------------------
set_db syn_generic_effort medium
set_db syn_map_effort     high
set_db syn_opt_effort     high

puts "\n========== 5a. GENERIC SYNTHESIS =========="
syn_generic
puts "\n========== 5b. TECHNOLOGY MAPPING =========="
syn_map
puts "\n========== 5c. OPTIMISATION =========="
syn_opt

#------------------------------------------------------------------------------
# 6. Outputs for Innovus
#------------------------------------------------------------------------------
puts "\n========== 6. WRITE OUTPUTS =========="
write_hdl > $OUT_DIR/${DESIGN}_netlist.v
write_sdc > $OUT_DIR/${DESIGN}_out.sdc
write_sdf -timescale ns -nonegchecks -recrem split -edges check_edge \
          > $OUT_DIR/${DESIGN}.sdf

#------------------------------------------------------------------------------
# 7. Reports
#------------------------------------------------------------------------------
puts "\n========== 7. REPORTS =========="
report_timing -nworst 10 > $RPT_DIR/timing.rpt
report_area              > $RPT_DIR/area.rpt
report_power             > $RPT_DIR/power.rpt
report_gates             > $RPT_DIR/gates.rpt
report_qor               > $RPT_DIR/qor.rpt
report_clock_gating      > $RPT_DIR/clock_gating.rpt

report_qor

puts "\n==========================================================="
puts " Genus flow complete for $DESIGN  (clock gating = $ENABLE_CG)"
puts "   Netlist : $OUT_DIR/${DESIGN}_netlist.v"
puts "   Reports : $RPT_DIR/"
puts "===========================================================\n"

gui_show
