`timescale 1ns/1ps

module tb_fruit_game;
    reg clk = 0;
    always #5 clk = !clk;
    reg tick = 0, start = 0, sample_valid = 0, sample_present = 0;
    reg [1:0] mode_switch = 0;
    reg [9:0] sample_x = 0;
    reg [8:0] sample_y = 0;
    wire playing, game_over, combo_bonus;
    wire [1:0] mode, next_mode, lives;
    wire [2:0] target_active, bomb;
    wire [29:0] target_x;
    wire [26:0] target_y;
    wire [6:0] remaining_time;
    wire [11:0] score, best;
    wire [29:0] cut_frames;
    wire [3:0] bomb_flash, combo_count;
    wire [5:0] bonus_frames;
    wire [4:0] intro_frames, score_flash, penalty_frames;
    wire [6:0] penalty_amount;
    wire new_best;

    fruit_game game (
        .clk(clk), .frame_tick(tick), .start_button(start), .mode_switch(mode_switch),
        .sample_valid(sample_valid), .sample_present(sample_present), .sample_x(sample_x), .sample_y(sample_y),
        .playing(playing), .game_over(game_over), .target_active(target_active),
        .bomb(bomb), .target_x(target_x), .target_y(target_y), .cursor_visible(),
        .cursor_x(), .cursor_y(), .mode(mode), .next_mode(next_mode), .lives(lives),
        .remaining_time(remaining_time), .combo_bonus(combo_bonus),
        .bomb_flash(bomb_flash), .combo_count(combo_count), .bonus_frames(bonus_frames),
        .intro_frames(intro_frames), .score_flash(score_flash), .penalty_frames(penalty_frames),
        .penalty_amount(penalty_amount), .new_best(new_best), .cut_x(), .cut_y(), .cut_frames(cut_frames),
        .cut_award(), .cut_style(), .score(score), .best(best), .sound()
    );

    task automatic step_frame;
        @(negedge clk); tick = 1;
        @(negedge clk); tick = 0;
    endtask

    task automatic sample(input bit present, input [9:0] x, input [8:0] y = 200);
        @(negedge clk);
        sample_present = present; sample_x = x; sample_y = y; sample_valid = 1;
        @(negedge clk); sample_valid = 0;
        step_frame();
    endtask

    task automatic start_round(input [1:0] selection);
        mode_switch = selection;
        start = 1; step_frame();
        start = 0;
    endtask

    task automatic set_targets(input [2:0] mask, input [2:0] hazards);
        @(negedge clk);
        game.target_active = mask;
        game.bomb = hazards;
        game.delay_frames = 63;
        game.wave_left = 0;
        for (integer slot = 0; slot < 3; slot = slot + 1) begin
            game.position_x[slot] = 13'(400 + 400 * slot);
            game.height[slot] = 13'd800;
            game.vx[slot] = 0;
            game.velocity[slot] = 0;
        end
    endtask

    task automatic wait_for_wave;
        while (target_active == 0) step_frame();
    endtask

    task automatic finish_wave;
        reg [2:0] before_mask;
        integer last_launch;
        integer frame;
        before_mask = target_active;
        last_launch = 0;
        frame = 0;
        while (game.wave_left != 0) begin
            step_frame();
            frame++;
            if (target_active != before_mask) begin
                if ($countones(target_active ^ before_mask) != 1 || frame - last_launch < 5)
                    $fatal(1,"Targets should launch individually with a delay.");
                before_mask = target_active;
                last_launch = frame;
            end
        end
    endtask

    task automatic clear_wave;
        @(negedge clk);
        game.target_active = 0;
    endtask

    task automatic expire(input [2:0] mask);
        @(negedge clk);
        for (integer slot = 0; slot < 3; slot = slot + 1)
            if (mask[slot]) begin
                game.height[slot] = 13'd1919;
                game.velocity[slot] = 1;
            end
        step_frame();
    endtask

    initial begin
        mode_switch = 1; #1;
        if (playing || mode != 1) $fatal(1,"The idle screen must show the selected mode.");
        start_round(0);
        if (mode != 0 || lives != 3 || remaining_time != 0) $fatal(1,"Wrong Classic start.");
        wait_for_wave();
        if (target_active != 1 || bomb[0]) $fatal(1,"Classic should launch a single fruit.");
        begin
            reg [9:0] x_before;
            reg [8:0] y_before;
            x_before = target_x[9:0];
            y_before = target_y[8:0];
            step_frame();
            if (target_y[8:0] >= y_before ||
                (x_before < 320 ? target_x[9:0] <= x_before : target_x[9:0] >= x_before))
                $fatal(1,"Fruit did not travel upward and inward.");
        end

        mode_switch = 1;
        start = 1; step_frame(); start = 0;
        if (mode != 0 || next_mode != 1 || lives != 3) $fatal(1,"A switch or button changed the active round.");
        set_targets(3'b111, 0);
        expire(3'b001);
        if (lives != 2 || !playing) $fatal(1,"First missed fruit did not consume one chance.");
        sample(1,160);
        sample(1,240);
        expire(3'b100);
        if (lives != 1 || !playing) $fatal(1,"Second missed fruit ended the game.");
        set_targets(3'b001, 0);
        expire(3'b001);
        if (playing || !game_over || lives != 0 || score != 12'h001 || best != 12'h001)
            $fatal(1,"Third miss must end Classic and settle the open stroke.");

        start_round(0);
        set_targets(3'b011, 3'b010);
        sample(1,50);
        sample(1,250);
        if (!game_over || playing || score != 12'h001 || bomb_flash != 9)
            $fatal(1,"Classic bomb should end the game with same-frame fruit counted.");

        start_round(1);
        if (mode != 1 || remaining_time != 60 || best != 0) $fatal(1,"Wrong Arcade start.");
        wait_for_wave();
        if ($countones(target_active) != 1) $fatal(1,"Arcade first fruit should launch alone.");
        finish_wave();
        if (|bomb) $fatal(1,"Opening wave should contain fruit only.");
        clear_wave(); wait_for_wave(); finish_wave();
        if (|bomb) $fatal(1,"Second wave should contain fruit only.");
        clear_wave(); wait_for_wave(); finish_wave();
        if (target_active != 3'b111 || $countones(bomb) != 1) $fatal(1,"Expected a mixed bomb wave.");

        set_targets(3'b111, 0);
        sample(1,50); sample(1,140); sample(1,240); sample(1,340);
        if (target_active != 0 || score != 0 || cut_frames == 0)
            $fatal(1,"Cuts should render immediately and score at the end of the stroke.");
        repeat (5) step_frame();
        if (score != 0) $fatal(1,"Stroke settled before the inactivity limit.");
        step_frame();
        if (score != 12'h005 || !combo_bonus || combo_count != 3 || bonus_frames != 39 || score_flash != 10) $fatal(1,"Three successive samples in one swipe should score five.");

        set_targets(3'b111, 0);
        sample(0,0); sample(1,50); sample(1,140);
        sample(0,0); sample(1,150); sample(1,240);
        sample(0,0); sample(1,250); sample(1,340); sample(0,0);
        if (score != 12'h008) $fatal(1,"Separate swipes were combined.");
        if (game.trail_valid != 0 || game.trail_energy != 0)
            $fatal(1,"The blade trail must clear when camera tracking is lost.");

        set_targets(3'b111, 3'b010);
        sample(1,50); sample(1,350); sample(0,0);
        if (score != 12'h002 || !playing || penalty_frames != 24 || penalty_amount != 8) $fatal(1,"Arcade bomb must cancel combo and deduct eight points.");
        set_targets(3'b001, 3'b001);
        sample(1,50); sample(1,150); sample(0,0);
        if (score != 0 || !playing) $fatal(1,"Arcade penalty should saturate at zero.");

        set_targets(3'b101, 0);
        sample(1,50); sample(1,140);
        sample(1,80);
        if (score != 12'h001) $fatal(1,"A direction reversal should settle the previous stroke.");
        sample(0,0); sample(1,350);
        if (!target_active[2]) $fatal(1,"Lost tracking must not bridge a path.");

        // Each 60 frame ticks consumes one second. An expiring round settles a last hit.
        @(negedge clk); game.remaining_time = 7'd1; game.second_frames = 0;
        repeat (57) step_frame();
        set_targets(3'b100, 0);
        if (remaining_time != 1 || !playing) $fatal(1,"Arcade counted down early.");
        sample(1,250); step_frame(); sample(1,350);
        if (playing || !game_over || remaining_time != 0 || score != 12'h002 || best != 12'h002 || !new_best)
            $fatal(1,"Arcade must settle the final-frame cut at timeout.");

        start_round(1);
        repeat (3599) step_frame();
        if (!playing || remaining_time != 1 || score != 0) $fatal(1,"Arcade must last 3600 ticks with no miss penalty.");
        step_frame();
        if (playing || remaining_time != 0 || best != 12'h002 || new_best) $fatal(1,"Arcade timeout or best retention failed.");

        start_round(3);
        if (mode != 2 || remaining_time != 90 || best != 0) $fatal(1,"Mode 11 must alias Zen.");
        begin : zen_launches
            reg [2:0] seen_sizes;
            reg [9:0] first_x;
            reg signed [8:0] first_vy;
            reg different_x, different_vy;
            seen_sizes = 0;
            different_x = 0;
            different_vy = 0;
            for (integer wave = 0; wave < 24; wave = wave + 1) begin
                wait_for_wave();
                if (wave == 0) begin
                    first_x = target_x[9:0];
                    first_vy = game.velocity[0];
                end else begin
                    if (target_x[9:0] != first_x) different_x = 1;
                    if (game.velocity[0] != first_vy) different_vy = 1;
                end
                finish_wave();
                if (|(bomb & target_active)) $fatal(1,"Zen spawned a bomb.");
                seen_sizes[$countones(target_active)-1] = 1;
                clear_wave();
            end
            if (!(&seen_sizes) || !different_x || !different_vy)
                $fatal(1,"Expected all group sizes and varying origins and speeds.");
        end
        set_targets(3'b001, 0);
        game.velocity[0] = -2;
        game.vx[0] = 16;
        step_frame();
        if (game.velocity[0] != -1 || target_x[9:0] != 102)
            $fatal(1,"Expected softened vertical acceleration and horizontal drift near the apex.");
        set_targets(3'b001, 0);
        sample(0,0); sample(1,50); sample(1,140);
        for (integer move = 1; move <= 8; move++) sample(1,10'(140 + 10*move));
        if (score != 0) $fatal(1,"The 150 ms stroke limit fired early.");
        sample(1,230);
        if (score != 12'h001) $fatal(1,"Continuous movement must settle after 150 ms.");
        while (playing) step_frame();
        if (remaining_time != 0 || !game_over || best != 12'h001) $fatal(1,"Zen timer or best failed.");
        start_round(2);
        if (mode != 2 || remaining_time != 90) $fatal(1,"Mode 10 must select Zen.");
        repeat (5399) step_frame();
        if (!playing || remaining_time != 1) $fatal(1,"Zen must last exactly 5400 ticks.");
        step_frame();
        if (playing || remaining_time != 0) $fatal(1,"Zen ran past 5400 ticks.");
        start_round(0);
        if (best != 12'h001) $fatal(1,"Classic best was overwritten by Arcade or Zen.");
        $display("PASS mode lock, fruit waves, Classic misses and bombs, Arcade strokes and scoring, Zen and separate bests");
        $finish;
    end

    initial begin
        #1_000_000;
        $fatal(1,"Game test timed out.");
    end
endmodule
