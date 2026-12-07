`timescale 1ns/1ps
module camera_tracker_top (
    input wire clk100mhz,
    input wire cam_pclk, cam_vsync, cam_href,
    input wire [7:0] cam_data,
    output wire cam_xclk, cam_reset_n, cam_pwdn,
    inout wire cam_sioc, cam_siod,
    output wire [7:0] led,
    output wire [3:0] vga_r, vga_g, vga_b,
    output wire vga_hsync, vga_vsync,
    output wire audio_pwm, audio_enable,
    input wire usb_uart_rx,
    output wire usb_uart_tx,
    output wire flash_cs_n, flash_mosi, flash_wp_n, flash_hold_n,
    input wire flash_miso
);
    ov7670_xclk camera_clock (.clk100mhz(clk100mhz), .xclk(cam_xclk));
    assign cam_pwdn = 1'b0;

    wire scl_low, sda_low, configured, no_ack;
    (* ASYNC_REG = "TRUE" *) reg [1:0] sda_sync = '1;
    always @(posedge clk100mhz) sda_sync <= {sda_sync[0], cam_siod};
    assign cam_sioc = scl_low ? 1'b0 : 1'bz;
    assign cam_siod = sda_low ? 1'b0 : 1'bz;
    ov7670_init init_camera (
        .clk(clk100mhz), .reset_n(cam_reset_n),
        .scl_low(scl_low), .sda_low(sda_low), .sda(sda_sync[1]),
        .done(configured), .no_ack(no_ack)
    );

    (* ASYNC_REG = "TRUE" *) reg [2:0] config_sync = 0;
    always @(posedge cam_pclk) config_sync <= {config_sync[1:0], configured};
    wire reset_capture = !config_sync[2];
    wire pixel_valid, frame_end, frame_ok;
    wire [9:0] pixel_x, hand_x;
    wire [8:0] pixel_y, hand_y;
    wire [11:0] pixel_rgb;
    wire frame_ready, result_valid, hand_present;
    ov7670_capture capture (
        .clk(cam_pclk), .rst(reset_capture), .vsync(cam_vsync), .href(cam_href),
        .data(cam_data), .pixel_valid(pixel_valid), .frame_end(frame_end),
        .frame_ok(frame_ok), .pixel_x(pixel_x), .pixel_y(pixel_y), .pixel_rgb(pixel_rgb)
    );
    camera_snapshot usb_snapshot (
        .clk100mhz(clk100mhz), .uart_rx(usb_uart_rx), .uart_tx(usb_uart_tx),
        .cam_clk(cam_pclk), .cam_reset(reset_capture), .pixel_valid(pixel_valid),
        .frame_end(frame_end), .frame_ok(frame_ok), .pixel_x(pixel_x),
        .pixel_y(pixel_y), .pixel_rgb(pixel_rgb)
    );
    glove_tracker #(
        .FRAME_WIDTH(640), .FRAME_HEIGHT(480), .SATURATED_RED_ONLY(1'b1)
    ) tracker (
        .clk(cam_pclk), .rst(reset_capture), .pixel_valid(pixel_valid),
        .pixel_x(pixel_x), .pixel_y(pixel_y), .pixel_rgb(pixel_rgb),
        .red_min(4'd8), .red_delta(4'd3), .frame_end(frame_end),
        .frame_ready(frame_ready), .pixel_match(),
        .result_valid(result_valid), .hand_present(hand_present),
        .hand_x(hand_x), .hand_y(hand_y)
    );

    // Use the same mirrored coordinate space for the cursor, hit tests and LEDs.
    wire [9:0] screen_hand_x = 10'd639 - hand_x;
    reg valid_frame = 0;
    reg frame_toggle = 0;
    reg [3:0] result_lights = 0;
    always @(posedge cam_pclk) begin
        if (reset_capture) begin
            valid_frame <= 0;
            frame_toggle <= 0;
            result_lights <= 0;
        end else begin
            if (frame_end) begin
                valid_frame <= frame_ok && frame_ready;
                if (frame_ok && frame_ready) frame_toggle <= !frame_toggle;
                else result_lights <= 0;
            end
            if (result_valid && valid_frame) begin
                result_lights[0] <= hand_present;
                result_lights[1] <= hand_present && screen_hand_x < 10'd213;
                result_lights[2] <= hand_present && screen_hand_x >= 10'd213 && screen_hand_x < 10'd427;
                result_lights[3] <= hand_present && screen_hand_x >= 10'd427;
            end
        end
    end

    (* ASYNC_REG = "TRUE" *) reg [1:0] heartbeat_sync = 0;
    (* ASYNC_REG = "TRUE" *) reg [3:0] result_meta = 0, result_sync = 0;
    reg last_heartbeat = 0;
    reg live = 0;
    reg near_30_fps = 0;
    // Valid frame intervals for 29–31 fps, in 100 MHz clock cycles.
    localparam [26:0] MIN_FRAME_INTERVAL = 27'd3_225_806;
    localparam [26:0] MAX_FRAME_INTERVAL = 27'd3_448_275;
    reg [26:0] idle_cycles = 0;
    always @(posedge clk100mhz) begin
        result_meta <= result_lights;
        result_sync <= result_meta;
        heartbeat_sync <= {heartbeat_sync[0], frame_toggle};
        last_heartbeat <= heartbeat_sync[1];
        if (last_heartbeat != heartbeat_sync[1]) begin
            near_30_fps <= live && idle_cycles >= MIN_FRAME_INTERVAL - 1'b1 &&
                           idle_cycles <= MAX_FRAME_INTERVAL - 1'b1;
            idle_cycles <= 0;
            live <= 1;
        end else if (live) begin
            idle_cycles <= idle_cycles + 1'b1;
            if (idle_cycles == 27'd99_999_999) live <= 0;
        end
    end

    wire pixel_clk, frame_tick, overlay_pixel;
    wire [9:0] scan_x, scan_y;
    wire [11:0] game_rgb;
    vga_pixel_clock display_clock (.clk100mhz(clk100mhz), .pixel_clk(pixel_clk));

    wire sample_valid, sample_present;
    wire [9:0] sample_x, cursor_x;
    wire [39:0] target_x;
    wire [7:0] fruit_type;
    wire [8:0] sample_y, cursor_y;
    wire [35:0] target_y;
    wire [39:0] trail_x;
    wire [35:0] trail_y;
    wire [3:0] trail_valid, trail_energy;
    wire [55:0] cut_direction;
    tracking_mailbox tracking (
        .src_clk(cam_pclk), .src_valid(result_valid), .src_present(hand_present && valid_frame),
        .src_x(screen_hand_x), .src_y(hand_y), .dst_clk(pixel_clk),
        .dst_valid(sample_valid), .dst_present(sample_present), .dst_x(sample_x), .dst_y(sample_y)
    );

    wire playing, game_over, cursor_visible;
    wire [3:0] target_active, bomb;
    wire [1:0] mode, lives, sound;
    wire [1:0] selected_mode, hover_card, countdown;
    wire [6:0] hover_frames;
    wire menu_visible, countdown_visible, start_round, hold_round, paused, hand_visible;
    wire [6:0] remaining_time;
    wire [3:0] combo_count;
    wire [5:0] bonus_frames, record_frames;
    wire [4:0] intro_frames, score_flash, penalty_frames;
    wire new_best;
    wire [9:0] bomb_x;
    wire [8:0] bomb_y;
    wire [6:0] penalty_amount;
    wire [2:0] camera_tint;
    wire [3:0] bomb_flash;
    wire [79:0] cut_x;
    wire [71:0] cut_y;
    wire [39:0] cut_frames;
    wire [39:0] cut_award;
    wire [15:0] cut_style;
    wire [11:0] target_power;
    wire [7:0] freeze_frames;
    wire [8:0] double_frames;
    wire [3:0] rain_left, result_combo;
    wire rush, rush_tick, shield, best_loaded, flash_clock, configuration_done;
    wire [35:0] best_table, saved_best, result_counts;
    wire [37:0] combo_path;
    (* ASYNC_REG = "TRUE" *) reg [1:0] config_eos = 0;
    reg [5:0] flash_warmup = 0;
    reg [5:0] rotation = 0;
    always @(posedge pixel_clk) begin
        config_eos <= {config_eos[0],configuration_done};
        if (config_eos[1] && !(&flash_warmup)) flash_warmup <= flash_warmup + 1'b1;
        if (frame_tick && playing && !hold_round && freeze_frames == 0) rotation <= rotation + 1'b1;
    end
    assign flash_wp_n = 1;
    assign flash_hold_n = 1;
    STARTUPE2 config_io (
        .EOS(configuration_done), .CLK(1'b0), .GSR(1'b0), .GTS(1'b0),
        .KEYCLEARB(1'b1), .PACK(1'b0),
        .USRCCLKO((&flash_warmup) ? flash_clock : flash_warmup[2]), .USRCCLKTS(1'b0),
        .USRDONEO(1'b1), .USRDONETS(1'b1)
    );
    fruit_best_flash storage (
        .clk(pixel_clk), .enabled(&flash_warmup), .game_best(best_table), .loaded(best_loaded),
        .saved_best(saved_best), .flash_cs_n(flash_cs_n), .flash_sck(flash_clock),
        .flash_mosi(flash_mosi), .flash_miso(flash_miso)
    );
    wire [11:0] score, best;
    hand_menu menu (
        .clk(pixel_clk), .frame_tick(frame_tick), .game_over(game_over),
        .sample_valid(sample_valid), .sample_present(sample_present), .sample_x(sample_x), .sample_y(sample_y),
        .menu_visible(menu_visible), .countdown_visible(countdown_visible),
        .start_round(start_round), .hold_round(hold_round), .paused(paused), .hand_visible(hand_visible),
        .selected_mode(selected_mode), .hover_card(hover_card), .hover_frames(hover_frames), .countdown(countdown)
    );

    fruit_game game (
        .clk(pixel_clk), .frame_tick(frame_tick), .start_button(start_round), .pause_round(hold_round),
        .mode_switch(selected_mode), .sample_valid(sample_valid),
        .sample_present(sample_present), .sample_x(sample_x), .sample_y(sample_y),
        .saved_best_valid(best_loaded), .saved_best(saved_best), .best_table(best_table),
        .target_power(target_power), .freeze_frames(freeze_frames), .double_frames(double_frames),
        .rain_left(rain_left), .shield(shield), .rush(rush), .rush_tick(rush_tick),
        .result_counts(result_counts), .result_combo(result_combo), .combo_path(combo_path),
        .playing(playing), .game_over(game_over), .target_active(target_active),
        .bomb(bomb), .target_x(target_x), .fruit_type(fruit_type), .target_y(target_y),
        .cursor_visible(cursor_visible), .cursor_x(cursor_x), .cursor_y(cursor_y),
        .remaining_time(remaining_time), .mode(mode), .next_mode(), .lives(lives), .score(score),
        .bomb_flash(bomb_flash), .combo_bonus(), .combo_count(combo_count), .bonus_frames(bonus_frames),
        .intro_frames(intro_frames), .score_flash(score_flash), .new_best(new_best), .record_frames(record_frames),
        .bomb_x(bomb_x), .bomb_y(bomb_y), .penalty_frames(penalty_frames), .penalty_amount(penalty_amount), .cut_x(cut_x), .cut_y(cut_y),
        .cut_frames(cut_frames), .cut_award(cut_award), .cut_style(cut_style), .cut_direction(cut_direction),
        .trail_x(trail_x), .trail_y(trail_y), .trail_valid(trail_valid), .trail_energy(trail_energy),
        .best(best), .sound(sound)
    );
    game_display #(.TEXTURED_FRUIT(1)) graphics (
        .pixel_clk(pixel_clk), .rotation_frame(rotation[5:3]),
        .target_power(target_power), .freeze_frames(freeze_frames), .double_frames(double_frames),
        .rain_left(rain_left), .shield(shield), .rush(rush),
        .result_counts(result_counts), .result_combo(result_combo), .combo_path(combo_path),
        .x(scan_x), .y(scan_y), .playing(playing), .game_over(game_over),
        .target_active(target_active), .bomb(bomb), .cursor_visible(cursor_visible && hand_visible),
        .target_x(target_x), .fruit_type(fruit_type), .target_y(target_y), .cursor_x(cursor_x), .cursor_y(cursor_y),
        .remaining_time(remaining_time), .mode(countdown_visible ? selected_mode : mode),
        .menu_visible(menu_visible), .countdown_visible(countdown_visible), .paused(paused),
        .hover_card(hover_card), .hover_frames(hover_frames), .countdown(countdown), .lives(lives), .score(score),
        .bomb_flash(bomb_flash), .camera_tint(camera_tint), .combo_count(combo_count), .bonus_frames(bonus_frames),
        .intro_frames(intro_frames), .score_flash(score_flash), .new_best(new_best), .record_frames(record_frames),
        .bomb_x(bomb_x), .bomb_y(bomb_y), .penalty_frames(penalty_frames), .penalty_amount(penalty_amount), .cut_x(cut_x), .cut_y(cut_y),
        .cut_frames(cut_frames), .cut_award(cut_award), .cut_style(cut_style), .cut_direction(cut_direction),
        .trail_x(trail_x), .trail_y(trail_y), .trail_valid(trail_valid), .trail_energy(trail_energy),
        .best(best), .color(game_rgb), .overlay_pixel(overlay_pixel)
    );
    camera_vga display (
        .cam_clk(cam_pclk), .cam_reset(reset_capture), .pixel_valid(pixel_valid),
        .frame_end(frame_end), .frame_ok(frame_ok), .pixel_x(pixel_x), .pixel_y(pixel_y),
        .pixel_rgb(pixel_rgb), .vga_clk(pixel_clk),
        .overlay_pixel(overlay_pixel), .game_rgb(game_rgb), .camera_tint(camera_tint),
        .scan_x(scan_x), .scan_y(scan_y), .frame_tick(frame_tick),
        .vga_rgb({vga_r, vga_g, vga_b}), .vga_hsync(vga_hsync), .vga_vsync(vga_vsync)
    );
    game_audio audio (
        .clk(pixel_clk), .sound(sound), .rush_tick(rush_tick),
        .final_seconds(remaining_time <= 3), .audio_pwm(audio_pwm), .audio_enable(audio_enable)
    );

    assign led[0] = configured;
    assign led[1] = live;
    assign led[5:2] = live ? result_sync : 4'b0;
    assign led[6] = no_ack;
    assign led[7] = live && near_30_fps && idle_cycles < MAX_FRAME_INTERVAL;
endmodule
