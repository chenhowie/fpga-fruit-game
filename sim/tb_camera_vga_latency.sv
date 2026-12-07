`timescale 1ns/1ps
module tb_camera_vga_latency;
    reg cam_clk = 0, vga_clk = 0;
    always #13 cam_clk = !cam_clk;
    always #20 vga_clk = !vga_clk;

    reg reset = 1, valid = 0, frame_end = 0;
    reg [11:0] pixel = 0;
    reg [9:0] camera_x = 0;
    reg [8:0] camera_y = 0;
    reg [3:0] bomb_flash = 0;
    reg [29:0] effect_frames = 18;
    wire overlay;
    wire [11:0] game_rgb;
    wire [9:0] x, y;
    wire [11:0] rgb;

    camera_vga dut (
        .cam_clk(cam_clk), .cam_reset(reset), .pixel_valid(valid),
        .frame_end(frame_end), .frame_ok(1'b1), .pixel_x(camera_x), .pixel_y(camera_y),
        .pixel_rgb(pixel), .vga_clk(vga_clk), .overlay_pixel(overlay),
        .game_rgb(game_rgb), .scan_x(x), .scan_y(y), .frame_tick(),
        .vga_rgb(rgb), .vga_hsync(), .vga_vsync()
    );

    game_display graphics (
        .x(x), .y(y), .playing(1'b1), .game_over(1'b0),
        .target_active(3'b111), .bomb(3'b100), .cursor_visible(1'b1),
        .target_x({10'd520,10'd420,10'd320}), .target_y({9'd200,9'd200,9'd200}), .cursor_x(10'd100), .cursor_y(9'd100),
        .remaining_time(7'd27), .bomb_flash(bomb_flash), .combo_bonus(1'b1),
        .cut_vertical(6'b0), .trail_x({10'd0,10'd0,10'd30,10'd60}),
        .trail_y({9'd0,9'd0,9'd100,9'd100}), .trail_valid(4'b0011), .trail_energy(4'd13),
        .cut_x(60'd220), .cut_y(54'd260), .cut_frames(effect_frames),
        .cut_award(12'd2), .cut_style(12'd0), .mode(2'd1), .next_mode(2'd2), .lives(2'd3), .score(12'd0), .best(12'd0),
        .color(game_rgb), .overlay_pixel(overlay)
    );

    task automatic send_pixel(input [9:0] column, input [8:0] row, input [11:0] color);
        @(negedge cam_clk);
        valid = 1;
        camera_x = column;
        camera_y = row;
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

    task automatic check_pixel(input [9:0] column, input [9:0] row, input [11:0] expected);
        at_position(column,row);
        @(posedge vga_clk); #1;
        if (rgb !== expected) $fatal(1,"VGA pixel (%0d,%0d) expected %h got %h",column,row,expected,rgb);
    endtask

    initial begin
        repeat (4) @(negedge cam_clk);
        reset = 0;
        send_pixel(0, 40, 12'h123);
        send_pixel(638, 40, 12'habc);
        finish_frame();

        // The first frame completes well before VGA blanking. Acknowledgement
        // comes during camera blanking, after frame_end but before any pixel.
        at_position(12,480);
        if (dut.display_bank !== 1)
            $fatal(1,"VGA did not release the old buffer early in blanking");
        send_pixel(0, 40, 12'h345);
        send_pixel(0, 300, 12'habc);
        check_pixel(0, 40, 12'habc);
        check_pixel(1, 40, 12'habc);
        check_pixel(639, 40, 12'h123);
        finish_frame();
        if (dut.published_bank !== 0)
            $fatal(1,"The camera skipped a frame despite the bank being free before its first pixel");

        // If release comes after a frame has begun, skip the entire frame.
        send_pixel(0, 40, 12'hbad);
        at_position(12,480);
        if (dut.display_bank !== 0)
            $fatal(1,"VGA did not accept the second camera frame");
        send_pixel(0, 40, 12'hdef);
        finish_frame();
        if (dut.published_bank !== 0)
            $fatal(1,"An incomplete camera frame was published");
        check_pixel(288, 8, 12'hdef); // Top-left pixel of TIME's T.
        check_pixel(514, 8, 12'hdef); // ARCADE label.
        check_pixel(400, 28, 12'h153); // Combo bonus highlight.
        check_pixel(639, 40, 12'h345);

        check_pixel(45, 100, 12'h5bd); // Older blade segment.
        check_pixel(80, 100, 12'h9ef); // Bright leading segment.
        check_pixel(100, 100, 12'hfff); // Cursor core.
        check_pixel(320, 200, 12'hf83);
        check_pixel(420, 200, 12'h8d2);
        check_pixel(520, 200, 12'hfab);
        check_pixel(214, 228, 12'hfff); // +2 score popup.
        bomb_flash = 8;
        check_pixel(3, 240, 12'hf22);
        bomb_flash = 0;
        effect_frames = 13;
        check_pixel(247, 255, 12'hf83); // Expanding juice particle.
        effect_frames = 18;
        check_pixel(218, 260, 12'hffd); // The split fruit's cut face.
        effect_frames = 13;
        check_pixel(214, 270, 12'hffd);
        at_position(220,270);
        if (overlay !== 0) $fatal(1,"The split fruit halves should move apart.");
        check_pixel(226, 270, 12'hffd);
        check_pixel(639, 300, 12'habc);
        check_pixel(639, 0, 12'h012);
        $display("PASS VGA mirror, game overlay, blanking handoff and partial-frame rejection");
        $finish;
    end

    initial begin
        #60_000_000;
        $fatal(1,"VGA latency test timed out");
    end
endmodule
