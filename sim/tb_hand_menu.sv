`timescale 1ns/1ps
module tb_hand_menu;
    reg clk = 0;
    always #5 clk = !clk;
    reg tick = 0, valid = 0, present = 0;
    reg [9:0] x = 320;
    reg [8:0] y = 250;
    wire menu, count, start_round, hold, paused, visible, playing, game_over;
    wire [1:0] mode, hover, number, active_mode;
    wire [6:0] progress;
    wire [6:0] remaining;
    wire [39:0] target_x;
    wire [35:0] target_y;
    wire [3:0] targets;
    wire [11:0] score;

    hand_menu ui (
        .clk(clk), .frame_tick(tick), .sample_valid(valid), .sample_present(present),
        .sample_x(x), .sample_y(y), .game_over(game_over), .menu_visible(menu),
        .countdown_visible(count), .start_round(start_round), .hold_round(hold),
        .paused(paused), .hand_visible(visible), .selected_mode(mode), .hover_card(hover),
        .hover_frames(progress), .countdown(number)
    );
    fruit_game round (
        .clk(clk), .frame_tick(tick), .start_button(start_round), .pause_round(hold),
        .mode_switch(mode), .saved_best_valid(1'b0), .saved_best(36'd0), .sample_valid(valid), .sample_present(present),
        .sample_x(x), .sample_y(y), .playing(playing), .game_over(game_over),
        .mode(active_mode), .remaining_time(remaining), .target_x(target_x),
        .target_y(target_y), .target_active(targets), .score(score)
    );

    task automatic frame(input bit send_sample, input bit on_screen, input [9:0] hand_x);
        @(negedge clk);
        valid = send_sample; present = on_screen; x = hand_x;
        @(negedge clk); valid = 0; tick = 1;
        @(negedge clk); tick = 0;
    endtask

    task automatic keep_hand(input integer frames, input [9:0] hand_x);
        for (integer f = 0; f < frames; f++) frame(f % 2 == 0,1,hand_x);
    endtask

    reg [39:0] held_x;
    reg [35:0] held_y;
    reg [6:0] held_seconds;
    reg [5:0] held_ticks, held_spawn;
    initial begin
        if (!menu) $fatal(1,"Expected a hand selection screen after boot.");
        keep_hand(15,100);
        if (hover != 0 || progress != 15 || count) $fatal(1,"Classic did not begin hover.");
        keep_hand(10,220);
        if (hover != 3 || progress != 0) $fatal(1,"The gap must clear the previous dwell.");
        keep_hand(119,320);
        if (hover != 1 || progress != 119 || count) $fatal(1,"Arcade selected before the dwell limit.");
        frame(1,0,320);
        if (count || progress != 0) $fatal(1,"Losing the hand must cancel an incomplete selection.");
        keep_hand(120,320);
        if (!count || number != 3 || mode != 1 || playing) $fatal(1,"Expected Arcade countdown.");
        keep_hand(59,520);
        if (number != 3 || mode != 1 || playing) $fatal(1,"Countdown advanced early or switched.");
        frame(1,0,520);
        repeat (80) frame(0,0,520);
        if (!paused || number != 3 || playing || visible) $fatal(1,"Countdown must freeze on hand loss.");
        keep_hand(11,520);
        if (!paused || number != 3) $fatal(1,"Unstable hand should not resume the countdown.");
        keep_hand(1,520);
        if (paused || number != 3) $fatal(1,"Resume must wait for the next tick.");
        keep_hand(1,520);
        if (number != 2) $fatal(1,"The countdown should resume from the held frame.");
        keep_hand(60,320);
        if (number != 1 || playing) $fatal(1,"Expected countdown 1.");
        keep_hand(60,320);
        if (!start_round || playing) $fatal(1,"Wrong start handshake.");
        keep_hand(1,320);
        if (!playing || active_mode != 1 || remaining != 60) $fatal(1,"Arcade did not start.");
        keep_hand(32,320);
        if (targets == 0) $fatal(1,"Need airborne fruit to verify freeze.");
        held_x = target_x; held_y = target_y; held_seconds = remaining;
        held_ticks = round.second_frames; held_spawn = round.spawner.wait_frames;
        frame(1,0,320);
        repeat (70) frame(0,0,320);
        if (!paused || !hold || target_x != held_x || target_y != held_y ||
            remaining != held_seconds || round.second_frames != held_ticks || round.spawner.wait_frames != held_spawn)
            $fatal(1,"Fruit, countdown, and spawn delay must all freeze immediately.");
        keep_hand(12,520);
        if (paused || hold || target_x != held_x) $fatal(1,"Pause should clear before motion resumes.");
        keep_hand(1,520);
        if ((target_x == held_x && target_y == held_y) || score != 0) $fatal(1,"Resume should move fruit without bridging a cut.");

        // If the camera stops sending results, the watchdog must also pause.
        repeat (6) frame(0,0,520);
        if (!paused || visible) $fatal(1,"Stale camera samples should pause.");
        keep_hand(13,520);
        @(negedge clk); round.remaining_time = 1; round.second_frames = 59;
        keep_hand(1,520);
        if (!game_over) $fatal(1,"Expected normal round completion.");
        keep_hand(121,520);
        if (menu || count) $fatal(1,"Results should wait for input.");
        y = 381;
        keep_hand(119,220);
        if (menu || count || progress != 119) $fatal(1,"Replay confirmed before two seconds.");
        keep_hand(1,220);
        if (!count || mode != 1 || number != 3) $fatal(1,"Replay must keep Arcade selected.");
        keep_hand(181,220);
        if (!playing || active_mode != 1) $fatal(1,"Replay did not start a new Arcade round.");
        @(negedge clk); round.remaining_time = 1; round.second_frames = 59;
        keep_hand(1,220);
        keep_hand(1,320);
        keep_hand(120,400);
        if (!menu || count) $fatal(1,"Menu result button must return to mode selection.");
        y = 250;
        keep_hand(120,520);
        if (!count || mode != 2 || number != 3) $fatal(1,"Zen card cannot be selected.");
        $display("PASS hand hover, countdown, immediate pause, automatic resume and result flow");
        $finish;
    end
    initial begin
        #100000;
        $fatal(1,"Hand-menu test timed out");
    end
endmodule
