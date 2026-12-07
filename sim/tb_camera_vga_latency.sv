`timescale 1ns/1ps
module tb_camera_vga_latency;
    reg cam_clk = 0, vga_clk = 0;
    always #13 cam_clk = !cam_clk;
    always #20 vga_clk = !vga_clk;

    reg reset = 1, valid = 0, frame_end = 0;
    reg [11:0] pixel = 0;
    wire [9:0] x, y;
    wire [11:0] rgb;

    camera_vga dut (
        .cam_clk(cam_clk), .cam_reset(reset), .pixel_valid(valid),
        .frame_end(frame_end), .frame_ok(1'b1), .pixel_x(10'd0), .pixel_y(9'd0),
        .pixel_rgb(pixel), .vga_clk(vga_clk), .preview_mode(1'b1), .inset_pixel(1'b0),
        .game_rgb(12'b0), .scan_x(x), .scan_y(y), .frame_tick(),
        .vga_rgb(rgb), .vga_hsync(), .vga_vsync()
    );

    task automatic first_pixel(input [11:0] color);
        @(negedge cam_clk);
        valid = 1;
        pixel = color;
        @(negedge cam_clk);
        valid = 0;
    endtask

    task automatic finish_frame;
        @(negedge cam_clk);
        frame_end = 1;
        @(negedge cam_clk);
        frame_end = 0;
    endtask

    task automatic at_position(input [9:0] scan_x, input [9:0] scan_y);
        @(negedge vga_clk);
        while (x != scan_x || y != scan_y) @(negedge vga_clk);
    endtask

    task automatic check_first_pixel(input [11:0] expected);
        at_position(0,0);
        @(posedge vga_clk); #1;
        if (rgb !== expected) $fatal(1,"VGA pixel (0,0) expected %h got %h",expected,rgb);
    endtask

    initial begin
        repeat (4) @(negedge cam_clk);
        reset = 0;
        first_pixel(12'h123);
        finish_frame();

        // The first frame completes well before VGA blanking. Acknowledgement
        // comes during camera blanking, after frame_end but before any pixel.
        at_position(12,480);
        if (dut.display_bank !== 1)
            $fatal(1,"VGA did not release the old buffer early in blanking");
        first_pixel(12'h345);
        check_first_pixel(12'h123);
        finish_frame();
        if (dut.published_bank !== 0)
            $fatal(1,"The camera skipped a frame despite the bank being free before its first pixel");

        // If release comes after a frame has begun, skip the entire frame.
        first_pixel(12'hbad);
        at_position(12,480);
        if (dut.display_bank !== 0)
            $fatal(1,"VGA did not accept the second camera frame");
        first_pixel(12'hdef);
        finish_frame();
        if (dut.published_bank !== 0)
            $fatal(1,"An incomplete camera frame was published");
        check_first_pixel(12'h345);
        $display("PASS VGA releases in blanking, retains first pixel and rejects partial frames");
        $finish;
    end

    initial begin
        #40_000_000;
        $fatal(1,"VGA latency test timed out");
    end
endmodule
