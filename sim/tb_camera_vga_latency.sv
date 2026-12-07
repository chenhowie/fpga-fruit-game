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
    reg [39:0] effect_frames = 24;
    reg [55:0] effect_directions = 56'd64; // The fixture starts with a vertical cut.
    reg [79:0] popup_origins = 220;
    reg sample_graphics = 0, direct_graphics = 0;
    reg playing = 1, game_over = 0, new_best = 0;
    reg [6:0] dwell = 60;
    reg [5:0] bonus_frames = 0;
    reg [4:0] intro_frames = 0;
    reg [1:0] selected_mode = 1;
    reg menu_visible = 0, countdown_visible = 0, paused = 0;
    reg [9:0] direct_x = 0, direct_y = 0;
    wire [2:0] camera_tint;
    wire overlay;
    wire [11:0] game_rgb;
    wire [9:0] x, y;
    wire [11:0] rgb;

    camera_vga dut (
        .cam_clk(cam_clk), .cam_reset(reset), .pixel_valid(valid),
        .frame_end(frame_end), .frame_ok(1'b1), .pixel_x(camera_x), .pixel_y(camera_y),
        .pixel_rgb(pixel), .vga_clk(vga_clk), .overlay_pixel(overlay),
        .game_rgb(game_rgb), .camera_tint(camera_tint), .scan_x(x), .scan_y(y), .frame_tick(),
        .vga_rgb(rgb), .vga_hsync(), .vga_vsync()
    );

    game_display graphics (
        .pixel_clk(vga_clk), .rotation_frame(3'd0),
        .target_power(12'd0), .freeze_frames(8'd0), .double_frames(9'd0),
        .rain_left(4'd0), .shield(1'b0), .rush(1'b0),
        .result_counts(36'd0), .result_combo(4'd0), .combo_path(38'd0),
        .x(direct_graphics ? direct_x : sample_graphics ? x : 10'd1023),
        .y(direct_graphics ? direct_y : sample_graphics ? y : 10'd1023),
        .playing(playing), .game_over(game_over),
        .target_active(4'b1111), .bomb(4'b0100), .fruit_type({2'd0,2'd0,2'd2,2'd1}), .cursor_visible(1'b1),
        .target_x({10'd250,10'd520,10'd420,10'd320}), .target_y({9'd200,9'd200,9'd200,9'd200}), .cursor_x(10'd100), .cursor_y(9'd100),
        .remaining_time(7'd27), .bomb_flash(bomb_flash), .camera_tint(camera_tint), .combo_count(4'd3), .bonus_frames(bonus_frames),
        .intro_frames(intro_frames), .score_flash(5'd0), .new_best(new_best), .record_frames(6'd0),
        .bomb_x(10'd140), .bomb_y(9'd200), .penalty_frames(5'd0), .penalty_amount(7'd0),
        .cut_direction(effect_directions), .trail_x({10'd0,10'd0,10'd30,10'd60}),
        .trail_y({9'd0,9'd0,9'd100,9'd100}), .trail_valid(4'b0011), .trail_energy(4'd13),
        .cut_x(popup_origins), .cut_y(72'd260), .cut_frames(effect_frames),
        .cut_award(40'd2), .cut_style(16'd1), .mode(selected_mode),
        .menu_visible(menu_visible), .countdown_visible(countdown_visible), .paused(paused),
        .hover_card(2'd1), .hover_frames(dwell), .countdown(2'd3), .lives(2'd3), .score(12'd0), .best(12'd0),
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
        sample_graphics = 1;
        @(posedge vga_clk); #1;
        sample_graphics = 0;
        if (rgb !== expected) $fatal(1,"VGA pixel (%0d,%0d) expected %h got %h",column,row,expected,rgb);
    endtask

    task automatic check_overlay(input [9:0] column, row, input [11:0] expected);
        direct_x = column;
        direct_y = row;
        #1;
        if (!overlay || game_rgb !== expected)
            $fatal(1,"Overlay (%0d,%0d): expected %h, got %h with enable %b",
                   column,row,expected,game_rgb,overlay);
    endtask

    task automatic check_cut(input [9:0] column, row, input expected_body, expected_flash);
        direct_x = column; direct_y = row; #1;
        if (graphics.split_visible[0] !== expected_body || graphics.slash_flash[0] !== expected_flash)
            $fatal(1,"Cut angle %0d at (%0d,%0d): body=%b flash=%b, expected %b %b",
                   effect_directions[6:0],column,row,graphics.split_visible[0],
                   graphics.slash_flash[0],expected_body,expected_flash);
    endtask

    initial begin
        repeat (4) @(negedge cam_clk);
        reset = 0;
        send_pixel(0, 60, 12'h123);
        send_pixel(638, 60, 12'habc);
        finish_frame();

        // The first frame completes well before VGA blanking. Acknowledgement
        // comes during camera blanking, after frame_end but before any pixel.
        at_position(12,480);
        if (dut.display_bank !== 1)
            $fatal(1,"VGA did not release the old buffer early in blanking");
        send_pixel(0, 60, 12'h345);
        send_pixel(14, 300, 12'habc);
        check_pixel(0, 60, 12'habc);
        check_pixel(1, 60, 12'habc);
        check_pixel(639, 60, 12'h123);
        finish_frame();
        if (dut.published_bank !== 0)
            $fatal(1,"The camera skipped a frame despite the bank being free before its first pixel");

        // If release comes after a frame has begun, skip the entire frame.
        send_pixel(0, 60, 12'hbad);
        at_position(12,480);
        if (dut.display_bank !== 0)
            $fatal(1,"VGA did not accept the second camera frame");
        send_pixel(0, 60, 12'hdef);
        finish_frame();
        if (dut.published_bank !== 0)
            $fatal(1,"An incomplete camera frame was published");
        check_pixel(639, 60, 12'h345);
        check_pixel(45, 100, 12'h5ce); // Older blade segment.
        check_pixel(80, 100, 12'hfff); // Bright leading segment.
        check_pixel(100, 100, 12'hfff); // Cursor core.
        check_pixel(250, 200, 12'hf35); // Cherry in the fourth slot.
        check_pixel(320, 200, 12'hf83);
        check_pixel(420, 200, 12'h8d2);
        check_pixel(520, 200, 12'hfab);
        check_pixel(204, 220, 12'hffd); // Large score popup.
        bomb_flash = 9;
        check_pixel(3, 240, 12'hc12);
        check_pixel(624, 300, 12'hc56); // Red tint preserves half of BG channels.
        bomb_flash = 0;
        check_pixel(625, 300, 12'habc);

        direct_graphics = 1;
        check_overlay(228,200,12'hf35); // Cherry is visible 22 pixels from its center.
        direct_x = 227; direct_y = 200; #1;
        if (overlay) $fatal(1,"Cherry drawing exceeded the new body radius.");
        bonus_frames = 39;
        check_overlay(153,69,12'hffd); // Top of the large Combo digit.
        direct_x = 320; direct_y = 112; #1;
        if (camera_tint != 3'b011) $fatal(1,"Combo impact should tint the camera.");
        bonus_frames = 0;
        effect_frames = 19;
        check_overlay(247, 255, 12'hf83); // Expanding juice particle.
        check_overlay(214, 270, 12'hffd);
        direct_x = 220; direct_y = 270; #1;
        if (overlay !== 0) $fatal(1,"The split fruit halves should move apart.");
        check_overlay(226, 270, 12'hffd);
        effect_directions = 0; // Horizontal cut. The halves move up and down.
        check_cut(228,270,0,0);
        check_cut(228,263,1,0);
        check_cut(212,277,1,0);
        effect_directions = 56'd16; // Down-right diagonal. The center has fallen to (220,270).
        check_cut(228,278,0,0);
        check_cut(212,262,0,0);
        check_cut(228,262,1,0);
        check_cut(212,278,1,0);
        check_overlay(225,264,12'hffd); // Angled cut face.
        effect_directions = 56'd48; // Up-right diagonal.
        check_cut(228,262,0,0);
        check_cut(212,278,0,0);
        check_cut(228,278,1,0);
        check_cut(212,262,1,0);
        effect_directions = 56'd8; // Shallow 1:2 cut.
        check_cut(230,275,0,0);
        check_cut(230,266,1,0);
        check_cut(210,274,1,0);
        effect_directions = 56'd104; // Steep negative 2:1 cut.
        check_cut(225,260,0,0);
        check_cut(230,280,1,0);
        check_cut(210,260,1,0);
        effect_frames = 22;
        check_cut(208,284,0,1); // Flash stays on the swipe line through the original center.
        check_cut(232,284,1,0); // Visible fruit here, but outside the flash.
        effect_directions = 56'd16;
        check_cut(244,284,0,1);
        check_cut(244,236,0,0);
        effect_directions = 56'd64;
        popup_origins = 0; effect_frames = 24;
        check_overlay(12, 220, 12'hffd); // Left-edge hit still shows the full popup.
        popup_origins = 639;
        check_overlay(595, 220, 12'hffd); // Right-edge hit stays on-screen.
        effect_frames = 0;
        intro_frames = 20;
        check_overlay(221,191,12'hbef); // Opening mode title.
        intro_frames = 0;
        playing = 0; game_over = 1; new_best = 1;
        check_overlay(248,272,12'hfd3); // NEW BEST on result card.
        game_over = 0;
        menu_visible = 1;
        direct_x = 16; direct_y = 8; #1;
        if (overlay) $fatal(1,"Menu should hide the previous round's HUD.");
        for (integer card = 0; card < 3; card++) begin
            integer left_pixel, right_pixel;
            left_pixel = 640;
            right_pixel = -1;
            for (integer row = 226; row < 254; row++) begin
                for (integer column = 24 + 200*card; column < 216 + 200*card; column++) begin
                    direct_x = 10'(column); direct_y = 10'(row); #1;
                    if (overlay && game_rgb == (card == 1 ? 12'hfff : 12'hbdf)) begin
                        if (column < left_pixel) left_pixel = column;
                        if (column > right_pixel) right_pixel = column;
                    end
                end
            end
            if (left_pixel >= right_pixel || left_pixel + right_pixel != 239 + 400*card)
                $fatal(1,"Mode card %d title is off-center: %d..%d", card,left_pixel,right_pixel);
        end
        check_overlay(330,187,12'h9f6); // Begins at the top center.
        check_overlay(417,248,12'h9f6); // Clockwise down the right.
        check_overlay(370,308,12'h9f6); // Halfway around the bottom.
        check_overlay(221,248,12'h596); // The left edge has yet to fill.
        dwell = 119;
        check_overlay(221,248,12'h9f6);
        check_overlay(302,188,12'h9f6); // Last stretch back to the top center.
        menu_visible = 0;
        countdown_visible = 1;
        check_overlay(305,238,12'hbfd); // First stroke of countdown digit 3.
        paused = 1;
        check_overlay(215,188,12'hbef); // First stroke of PAUSED.
        $display("PASS VGA mirror, game overlay, blanking handoff and partial-frame rejection");
        $finish;
    end

    initial begin
        #60_000_000;
        $fatal(1,"VGA latency test timed out");
    end
endmodule
