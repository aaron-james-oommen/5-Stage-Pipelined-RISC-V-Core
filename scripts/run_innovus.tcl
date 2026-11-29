#=============================================================================
#  run_innovus.tcl  -  Complete Cadence Innovus physical-design flow
#  Design   :  rv32i_core  (5-stage RV32I pipeline)
#  Library  :  gpdk045
#
#  Needs (from the Genus run):
#     ../outputs/rv32i_core_netlist.v
#     ../outputs/rv32i_core_out.sdc
#  and in this folder: rv32i_core.globals, mmmc.tcl
#
#  Run:
#     cd riscv/scripts
#     innovus -files run_innovus.tcl -log ../logs/innovus
#
#  A layout snapshot is saved to ../screens/ after every stage.
#=============================================================================

set DESIGN  rv32i_core
set OUT_DIR ../outputs
set RPT_DIR ../reports/pd
set SCR_DIR ../screens

file mkdir $OUT_DIR $RPT_DIR $SCR_DIR ../logs

proc snap {name} {
    global SCR_DIR
    fit
    dumpToGIF $SCR_DIR/$name.gif
}

#------------------------------------------------------------------------------
# 1. Design import
#------------------------------------------------------------------------------
puts "\n========== 1. DESIGN IMPORT =========="
source rv32i_core.globals
init_design
setDesignMode -process 45
snap 01_import

#------------------------------------------------------------------------------
# 2. Floorplan  (aspect 1.0, 60 % utilisation, 12 um margins)
#------------------------------------------------------------------------------
puts "\n========== 2. FLOORPLAN =========="
floorPlan -r 1.0 0.6 12 12 12 12
snap 02_floorplan

#------------------------------------------------------------------------------
# 3. Power planning
#------------------------------------------------------------------------------
puts "\n========== 3. POWER PLANNING =========="
globalNetConnect VDD -type pgpin -pin VDD -inst * -all
globalNetConnect VSS -type pgpin -pin VSS -inst * -all
globalNetConnect VDD -type tiehi -all
globalNetConnect VSS -type tielo -all

addRing -nets {VDD VSS} -type core_rings -follow core \
        -layer {top Metal9 bottom Metal9 left Metal8 right Metal8} \
        -width 2 -spacing 1 -offset 1
snap 03_power_rings

addStripe -nets {VDD VSS} -layer Metal8 -direction vertical \
          -width 1 -spacing 1 -set_to_set_distance 40 \
          -start_from left -start_offset 20

sroute -connect {corePin} -nets {VDD VSS}
snap 04_power_stripes_sroute

#------------------------------------------------------------------------------
# 4. Placement + pre-CTS optimisation
#------------------------------------------------------------------------------
puts "\n========== 4. PLACEMENT =========="
placeDesign
snap 05_placement

timeDesign -preCTS -outDir $RPT_DIR/preCTS -prefix preCTS
optDesign  -preCTS -outDir $RPT_DIR/preCTS_opt

#------------------------------------------------------------------------------
# 5. Clock tree synthesis
#------------------------------------------------------------------------------
puts "\n========== 5. CLOCK TREE SYNTHESIS =========="
create_ccopt_clock_tree_spec
ccopt_design
snap 06_cts

report_ccopt_clock_trees > $RPT_DIR/clock_tree.rpt
report_ccopt_skew_groups > $RPT_DIR/skew_groups.rpt

timeDesign -postCTS       -outDir $RPT_DIR/postCTS -prefix postCTS
timeDesign -postCTS -hold -outDir $RPT_DIR/postCTS -prefix postCTS_hold
optDesign  -postCTS -hold -outDir $RPT_DIR/postCTS_opt

#------------------------------------------------------------------------------
# 6. Routing + post-route optimisation
#------------------------------------------------------------------------------
puts "\n========== 6. ROUTING =========="
setNanoRouteMode -routeWithTimingDriven true -routeWithSiDriven true
routeDesign -globalDetail
snap 07_routed

setAnalysisMode -analysisType onChipVariation
timeDesign -postRoute       -outDir $RPT_DIR/postRoute -prefix postRoute
timeDesign -postRoute -hold -outDir $RPT_DIR/postRoute -prefix postRoute_hold
optDesign  -postRoute -setup -hold -outDir $RPT_DIR/postRoute_opt

#------------------------------------------------------------------------------
# 7. Filler cells (names read from the library)
#------------------------------------------------------------------------------
puts "\n========== 7. FILLER CELLS =========="
set fillers [dbGet head.libCells.name FILL*]
if {$fillers ne "0x0" && [llength $fillers] > 0} {
    puts "Using filler cells: $fillers"
    addFiller -cell $fillers -prefix FILLER
} else {
    puts "WARNING: no FILL* cells found in the library - skipping fillers"
}
snap 08_fillers

#------------------------------------------------------------------------------
# 8. Verification
#------------------------------------------------------------------------------
puts "\n========== 8. VERIFICATION =========="
verify_drc                   -report $RPT_DIR/drc.rpt
verifyConnectivity -type all -report $RPT_DIR/connectivity.rpt
verifyProcessAntenna         -report $RPT_DIR/antenna.rpt

#------------------------------------------------------------------------------
# 9. Final reports
#------------------------------------------------------------------------------
puts "\n========== 9. FINAL REPORTS =========="
report_area                          > $RPT_DIR/final_area.rpt
report_power -outfile                  $RPT_DIR/final_power.rpt
report_timing -max_paths 10          > $RPT_DIR/final_timing_setup.rpt
report_timing -early -max_paths 10   > $RPT_DIR/final_timing_hold.rpt
reportGateCount -outfile               $RPT_DIR/gate_count.rpt
summaryReport -noHtml -outfile         $RPT_DIR/summary.rpt

#------------------------------------------------------------------------------
# 10. Outputs: netlist, SDF, SPEF, GDSII, database
#------------------------------------------------------------------------------
puts "\n========== 10. OUTPUTS =========="
saveNetlist $OUT_DIR/${DESIGN}_pnr.v
write_sdf   $OUT_DIR/${DESIGN}_pnr.sdf
rcOut -spef $OUT_DIR/${DESIGN}.spef
streamOut   $OUT_DIR/${DESIGN}.gds -units 2000 -mode ALL
saveDesign  $OUT_DIR/${DESIGN}.enc
snap 09_final_layout

puts "\n==========================================================="
puts " Innovus flow complete for $DESIGN"
puts "   GDSII    : $OUT_DIR/${DESIGN}.gds"
puts "   Reports  : $RPT_DIR/"
puts "   Snapshots: $SCR_DIR/"
puts "===========================================================\n"
