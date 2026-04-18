cd   "C:/Program Files (x86)/eHiWay/eLinx3.0/bin/shell/bin"
set tclFile  "C:/Program Files (x86)/eHiWay/eLinx3.0/bin/shell/bin/run_bitgen_mb.tcl"
set dir "C:/Users/guoji/OneDrive/FPGA_Competetion/2026_CCIC/Project/elink_project_CICC/elink_project_CICC/CCIC_2026_test"
set prj CCIC_2026_test
set topEntity top
set seriesName "eHiChip6"
set deviceName EQ6HL130
set packageName CSG484_H
set synthName synth_1
set ImpleName imple_1
source $tclFile
run_bitgen $dir $prj $topEntity $seriesName $deviceName $packageName $synthName $ImpleName
exit 0
