`timescale 1ns/1ps

module tb_fruit_game;
    reg clk = 0;
    always #5 clk = !clk;
    reg tick = 0, start = 0, sample_valid = 0, sample_present = 0;
    reg [1:0] level_switch = 0;
    reg [9:0] sample_x = 0;
    reg [8:0] sample_y = 0;
    wire playing, game_over, cursor_visible;
    wire [2:0] target_active, bomb;
    wire [29:0] target_x;
    wire [26:0] target_y;
    wire [9:0] cursor_x;
    wire [8:0] cursor_y;
    wire [1:0] combo, difficulty, sound;
    wire [5:0] remaining_time;
    wire [3:0] bomb_flash;
    wire [2:0] time_bonus;
    wire [49:0] cut_x;
    wire [44:0] cut_y;
    wire [24:0] cut_frames;
    wire [9:0] cut_award, cut_style;
    wire [11:0] score, best;

    fruit_game game (
        .clk(clk), .frame_tick(tick), .start_button(start),
        .difficulty_switch(level_switch), .sample_valid(sample_valid),
        .sample_present(sample_present), .sample_x(sample_x), .sample_y(sample_y),
        .playing(playing), .game_over(game_over), .target_active(target_active),
        .bomb(bomb), .target_x(target_x), .target_y(target_y), .cursor_visible(cursor_visible),
        .cursor_x(cursor_x), .cursor_y(cursor_y), .remaining_time(remaining_time), .combo(combo),
        .bomb_flash(bomb_flash), .time_bonus(time_bonus), .cut_x(cut_x), .cut_y(cut_y),
        .cut_frames(cut_frames), .cut_award(cut_award), .cut_style(cut_style),
        .difficulty(difficulty), .score(score), .best(best), .sound(sound)
    );

    task automatic step_frame;
        @(negedge clk); tick = 1;
        @(negedge clk); tick = 0;
    endtask
    task automatic send_sample(input bit present, input [9:0] x, input [8:0] y);
        @(negedge clk);
        sample_present = present; sample_x = x; sample_y = y; sample_valid = 1;
        @(negedge clk); sample_valid = 0;
    endtask
    task automatic next_target;
        while (target_active == 0) step_frame();
    endtask
    task automatic swing(input integer slot);
        // Both samples lie outside the target. The segment crosses it.
        send_sample(0, 0, 0);
        step_frame();
        send_sample(1, target_x[10*slot +: 10] - 10'd32, target_y[9*slot +: 9] - 9'd8);
        step_frame();
        send_sample(1, target_x[10*slot +: 10] + 10'd32, target_y[9*slot +: 9]);
        step_frame();
    endtask
    task automatic restart;
        start = 1; step_frame();
        start = 0; step_frame();
    endtask

    integer left_launches = 0, right_launches = 0;
    reg [2:0] previous_active = 0;
    reg [2:0] goes_right = 0;
    reg [29:0] previous_x;
    reg [26:0] previous_y;
    reg [2:0] rose = 0;
    reg [2:0] fell = 0;
    reg [5:0] seconds_before;
    reg timer_tick;
    integer bomb_slot;
    reg saw_side_exit = 0;

    initial begin
        if (playing) $fatal(1,"Game should wait for start.");
        restart();
        if (!playing || remaining_time != 30 || difficulty != 0) $fatal(1,"Wrong easy-mode start.");

        repeat (58) step_frame();
        if (remaining_time != 30) $fatal(1,"Timer ran before a full second.");
        step_frame();
        if (remaining_time != 29) $fatal(1,"Timer did not decrement at 60 ticks.");

        // One swipe can score several fruit, with one independent effect each.
        restart();
        while (target_active != 3'b111) step_frame();
        @(negedge clk); game.remaining_time = 6'd59;
        force game.sliced = 3'b111;
        step_frame();
        release game.sliced;
        if (remaining_time != 60 || time_bonus < 1 || score != 12'h006 || combo != 3 ||
            cut_frames[14:0] != {5'd18,5'd18,5'd18} || cut_award[5:0] != {2'd3,2'd2,2'd1} || sound != 1)
            $fatal(1,"Multi-hit score, capped reward, or individual cut effects wrong.");
        repeat (18) step_frame();
        if (cut_frames != 0 || time_bonus != 0) $fatal(1,"Cut and timer effects did not expire.");

        // Cap aside, one normal fruit adds two seconds and leaves a popup.
        level_switch = 1;
        restart();
        if (remaining_time != 25 || difficulty != 1) $fatal(1,"Wrong normal-mode start.");
        next_target();
        send_sample(1, target_x[9:0] - 10'd32, target_y[8:0] - 9'd8);
        step_frame();
        send_sample(0,0,0);
        send_sample(1, target_x[9:0] + 10'd32, target_y[8:0]);
        step_frame();
        if (score != 0) $fatal(1,"A path across lost tracking counted as a swipe.");
        swing(0);
        if (score != 12'h001 || combo != 1 || remaining_time != 27 ||
            time_bonus != 2 || cut_frames[4:0] != 18) $fatal(1,"Normal fruit award wrong.");

        // Watch a real missed fruit and discount only the normal timer tick.
        next_target();
        while (target_active[0]) begin
            seconds_before = remaining_time;
            timer_tick = game.second_tick;
            step_frame();
        end
        if (remaining_time != seconds_before - {5'b0,timer_tick} || sound != 0 || combo != 0)
            $fatal(1,"A missed fruit changed time, played a sound, or did not clear combo.");

        // Verify hazard penalties on actual bomb spawns.
        for (integer level = 1; level <= 2; level++) begin
            level_switch = 2'(level);
            restart();
            if (remaining_time != (level == 1 ? 25 : 20)) $fatal(1,"Wrong level start.");
            if (level == 2) begin
                next_target();
                swing(0);
                if (remaining_time != 21 || time_bonus != 1 || combo != 1)
                    $fatal(1,"Hard mode should award exactly one second per cut.");
                next_target();
                swing(0);
                if (remaining_time != 22 || combo != 2 || cut_frames[4:0] == 0 ||
                    cut_frames[9:5] != 18)
                    $fatal(1,"A new launch or cut was blocked by the previous cut effect.");
            end
            while (!(|(target_active & bomb))) step_frame();
            bomb_slot = (target_active[0] && bomb[0]) ? 0 :
                        (target_active[1] && bomb[1]) ? 1 : 2;
            seconds_before = remaining_time;
            timer_tick = game.second_tick;
            case (bomb_slot)
                0: force game.sliced = 3'b001;
                1: force game.sliced = 3'b010;
                2: force game.sliced = 3'b100;
            endcase
            step_frame();
            release game.sliced;
            if (remaining_time != seconds_before - (level == 1 ? 5 : 10) - timer_tick ||
                bomb_flash != 8 || sound != 2 || combo != 0 || !playing)
                $fatal(1,"Bomb penalty or visual feedback wrong for level %0d.",level);
            repeat (8) step_frame();
            if (bomb_flash != 0) $fatal(1,"Bomb flash did not expire.");
        end

        while (playing) step_frame();
        if (!game_over || remaining_time != 0 || target_active != 0 || sound != 3)
            $fatal(1,"Timer expiry did not end the game.");
        if (best != 12'h006) $fatal(1,"Best score did not persist across rounds.");

        // Accelerate the timeout condition so a lethal bomb can be tested separately.
        restart();
        while (!(|(target_active & bomb))) step_frame();
        @(negedge clk); game.remaining_time = 6'd7;
        if (target_active[0] && bomb[0]) force game.sliced = 3'b001;
        else if (target_active[1] && bomb[1]) force game.sliced = 3'b010;
        else force game.sliced = 3'b100;
        step_frame();
        release game.sliced;
        if (playing || !game_over || remaining_time != 0 || bomb_flash != 8 || sound != 2)
            $fatal(1,"Lethal bomb did not saturate time to zero and flash.");

        // Isolate the event math for a swipe that hits a fruit and two bombs.
        restart();
        while (target_active != 3'b111) step_frame();
        @(negedge clk); game.remaining_time = 6'd25;
        seconds_before = remaining_time;
        timer_tick = game.second_tick;
        force game.bomb = 3'b110;
        force game.sliced = 3'b111;
        step_frame();
        release game.sliced;
        release game.bomb;
        if (remaining_time != seconds_before + 1 - 20 - timer_tick ||
            combo != 0 || score != 12'h001 || cut_award[1:0] != 1 || bomb_flash != 8)
            $fatal(1,"Simultaneous hits did not net all bonuses and bomb penalties.");

        // Observe actual launches and horizontal exits over one full LFSR sequence.
        level_switch = 0;
        restart();
        force game.remaining_time = 6'd60;
        while (left_launches + right_launches < 255) begin
            previous_active = target_active;
            previous_x = target_x;
            previous_y = target_y;
            step_frame();
            for (integer slot = 0; slot < 3; slot++) begin
                if (target_active[slot] && !previous_active[slot]) begin
                    if (target_x[10*slot +: 10] < 80) begin
                        left_launches++;
                        goes_right[slot] = 1;
                    end else if (target_x[10*slot +: 10] > 559) begin
                        right_launches++;
                        goes_right[slot] = 0;
                    end else $fatal(1,"Target did not start near an edge.");
                end else if (target_active[slot]) begin
                    if (goes_right[slot] ? target_x[10*slot +: 10] <= previous_x[10*slot +: 10] :
                                         target_x[10*slot +: 10] >= previous_x[10*slot +: 10])
                        $fatal(1,"Object moved horizontally in the wrong direction.");
                    if (target_y[9*slot +: 9] < previous_y[9*slot +: 9]) rose[slot] = 1;
                    if (target_y[9*slot +: 9] > previous_y[9*slot +: 9]) fell[slot] = 1;
                    if (target_x[10*slot +: 10] >= 640) $fatal(1,"Active target left screen.");
                end else if (previous_active[slot] && previous_y[9*slot +: 9] < 455) begin
                    if (previous_x[10*slot +: 10] >= 7 && previous_x[10*slot +: 10] < 633)
                        $fatal(1,"Target expired before crossing an edge.");
                    saw_side_exit = 1;
                end
            end
        end
        release game.remaining_time;
        if (left_launches < 127 || right_launches < 127 || !(&rose) || !(&fell) || !saw_side_exit)
            $fatal(1,"Unbalanced launches or incomplete arcs: %0d left, %0d right.",left_launches,right_launches);
        $display("PASS arcs (%0d left, %0d right), timer, misses, bonuses, bombs and effects",
                 left_launches,right_launches);
        $finish;
    end

    initial begin
        #1_000_000;
        $fatal(1,"Game test timed out.");
    end
endmodule
