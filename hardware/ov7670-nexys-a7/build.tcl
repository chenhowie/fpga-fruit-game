set source_dir [file dirname [file normalize [info script]]]
set build_dir [file join $source_dir build]
create_project -force ov7670_tracker $build_dir -part xc7a100tcsg324-1
set rtl_dir [file normalize [file join $source_dir .. .. rtl]]
foreach name {unsigned_divider glove_tracker} {
    add_files -fileset sources_1 -norecurse [file join $rtl_dir "$name.sv"]
}
foreach name {ov7670_init ov7670_capture ov7670_xclk camera_snapshot vga_pixel_clock camera_vga tracking_mailbox hand_menu fruit_rules fruit_arc fruit_spawner fruit_game game_display fruit_best_flash game_audio camera_tracker_top} {
    add_files -fileset sources_1 -norecurse [file join $source_dir "$name.sv"]
}
foreach image {fruit_sprites.mem fruit_sprite_palette.mem} {
    add_files -fileset sources_1 -norecurse [file join $source_dir $image]
}
add_files -fileset constrs_1 -norecurse [file join $source_dir nexys_a7_100t_camera.xdc]
set_property top camera_tracker_top [get_filesets sources_1]
update_compile_order -fileset sources_1
launch_runs impl_1 -to_step write_bitstream
wait_on_run impl_1
set bitstream [file join [get_property DIRECTORY [get_runs impl_1]] camera_tracker_top.bit]
if {![file exists $bitstream]} { error "Bitstream generation failed; see the Vivado run logs." }
open_run impl_1
report_timing_summary -file [file join $build_dir timing_summary.txt]
foreach check {max min} {
    set path [get_timing_paths -delay_type $check -max_paths 1]
    if {[llength $path] && [get_property SLACK $path] < 0} {
        error "Timing failed; see build/timing_summary.txt before programming."
    }
}
puts "Bitstream: $bitstream"
