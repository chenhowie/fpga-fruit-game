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
    wire [1:0] lives, combo, difficulty, sound;
    wire [11:0] score, best;

    fruit_game game (
        .clk(clk), .frame_tick(tick), .start_button(start),
        .difficulty_switch(level_switch), .sample_valid(sample_valid),
        .sample_present(sample_present), .sample_x(sample_x), .sample_y(sample_y),
        .playing(playing), .game_over(game_over), .target_active(target_active),
        .bomb(bomb), .target_x(target_x), .target_y(target_y), .cursor_visible(cursor_visible),
        .cursor_x(cursor_x), .cursor_y(cursor_y), .lives(lives), .combo(combo),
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

    initial begin
        if (playing) $fatal(1,"Game should wait for start.");
        level_switch = 2;
        restart();
        if (!playing || lives != 3 || difficulty != 2) $fatal(1,"Wrong initial game state.");
        next_target();

        send_sample(1, target_x[9:0] - 10'd32, target_y[8:0] - 9'd8);
        step_frame();
        send_sample(0, 0, 0);
        send_sample(1, target_x[9:0] + 10'd32, target_y[8:0]);
        step_frame();
        if (!target_active[0] || score != 0) $fatal(1,"Path crossed missing camera sample.");
        send_sample(1, cursor_x, cursor_y);
        step_frame();
        if (score != 0) $fatal(1,"Stationary cursor scored.");
        swing(0);
        if (target_active[0] || score != 12'h001 || best != score || combo != 1 || sound != 1)
            $fatal(1,"First fruit result wrong.");
        next_target();
        swing(0);
        if (score != 12'h003 || combo != 2) $fatal(1,"Combo did not award two points.");
        next_target();
        if (!bomb[0]) $fatal(1,"Expected a bomb on the third hard-mode launch.");
        swing(0);
        if (lives != 2 || score != 12'h003 || combo != 0 || sound != 2)
            $fatal(1,"Bomb result wrong.");
        next_target();
        swing(0);
        if (score != 12'h004 || combo != 1 || lives != 2)
            $fatal(1,"First fruit after damage must be worth one point.");

        while (target_active != 3'b111) step_frame();
        if (bomb != 3'b010) $fatal(1,"Expected two fruits and a bomb together.");
        // Exercise the simultaneous event resolver, independently of sprite positions.
        force game.sliced = 3'b111;
        step_frame();
        release game.sliced;
        if (lives != 1 || score != 12'h006 || combo != 0 || sound != 2)
            $fatal(1,"A bomb and two fruit in one frame must give two base points and clear combo.");
        next_target();
        swing(0);
        if (score != 12'h007 || combo != 1 || lives != 1)
            $fatal(1,"Combo did not recover after a simultaneous hit and penalty.");

        while (playing) step_frame();
        if (!game_over || lives != 0 || sound != 3 || combo != 0 || target_active != 0)
            $fatal(1,"Expected a missed fruit to end the game and clear targets.");
        level_switch = 0;
        restart();
        if (!playing || game_over || score != 0 || best != 12'h007 || lives != 3 || difficulty != 0)
            $fatal(1,"Restart should preserve best and honor new difficulty.");
        while (target_active != 3'b111) step_frame();
        if (|bomb) $fatal(1,"Easy mode should not spawn a bomb in the initial three slots.");
        force game.sliced = 3'b111;
        step_frame();
        release game.sliced;
        if (lives != 3 || score != 12'h006 || combo != 3 || target_active != 0)
            $fatal(1,"Three simultaneous fruit hits must score 1+2+3.");
        $display("PASS concurrent fruit, multi-hit combo, damage recovery, game over and restart");
        $finish;
    end
    initial begin
        #100000;
        $fatal(1,"Game test timed out.");
    end
endmodule
