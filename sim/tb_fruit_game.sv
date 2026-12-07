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
    wire [3:0] target_active, bomb;
    wire [39:0] target_x;
    wire [7:0] fruit_type;
    wire [35:0] target_y;
    wire [6:0] remaining_time;
    wire [11:0] score, best;
    wire [39:0] cut_frames;
    wire [3:0] bomb_flash, combo_count;
    wire [5:0] bonus_frames;
    wire [4:0] intro_frames, score_flash, penalty_frames;
    wire [6:0] penalty_amount;
    wire new_best;

    fruit_game game (
        .clk(clk), .frame_tick(tick), .start_button(start), .pause_round(1'b0), .mode_switch(mode_switch),
        .sample_valid(sample_valid), .sample_present(sample_present), .sample_x(sample_x), .sample_y(sample_y),
        .playing(playing), .game_over(game_over), .target_active(target_active),
        .bomb(bomb), .target_x(target_x), .fruit_type(fruit_type), .target_y(target_y), .cursor_visible(),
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

    task automatic set_targets(input [3:0] mask, input [3:0] hazards);
        @(negedge clk);
        game.target_active = mask;
        game.bomb = hazards;
        game.fruit_type = 8'h55;
        game.delay_frames = 63;
        game.wave_left = 0;
        for (integer slot = 0; slot < 4; slot = slot + 1) begin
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
        reg [3:0] before_mask;
        integer last_launch;
        integer frame;
        integer start_x [0:3];
        for (integer slot = 0; slot < 4; slot++)
            start_x[slot] = target_active[slot] ? int'(target_x[10*slot +: 10]) : -1;
        before_mask = target_active;
        last_launch = 0;
        frame = 0;
        while (game.wave_left != 0) begin
            step_frame();
            frame++;
            if (target_active != before_mask) begin
                if ($countones(target_active ^ before_mask) != 1 || frame - last_launch < 5)
                    $fatal(1,"Targets should launch individually with a delay.");
                for (integer slot = 0; slot < 4; slot++) begin
                    if (target_active[slot] && !before_mask[slot]) begin
                        start_x[slot] = int'(target_x[10*slot +: 10]);
                        for (integer other = 0; other < 4; other++)
                            if (other != slot && start_x[other] >= 0 &&
                                start_x[slot] - start_x[other] < 80 && start_x[other] - start_x[slot] < 80)
                                $fatal(1,"Batch origins are less than 80 pixels apart.");
                    end
                end
                before_mask = target_active;
                last_launch = frame;
            end
        end
    endtask

    task automatic clear_wave;
        @(negedge clk);
        game.target_active = 0;
    endtask

    task automatic expire(input [3:0] mask);
        @(negedge clk);
        for (integer slot = 0; slot < 4; slot = slot + 1)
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
        if (|(bomb & target_active)) $fatal(1,"Opening wave should contain fruit only.");
        clear_wave(); wait_for_wave(); finish_wave();
        if (|(bomb & target_active)) $fatal(1,"Second wave should contain fruit only.");
        clear_wave(); wait_for_wave(); finish_wave();
        if ($countones(target_active) < 2 || $countones(bomb & target_active) != 1) $fatal(1,"Expected a mixed bomb wave.");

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
            reg [2:0] seen_types;
            reg [39:0] previous_x;
            reg [35:0] previous_y;
            reg [3:0] previous_mask;
            seen_types = 0;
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
                seen_sizes[$countones(target_active)-2] = 1;
                for (integer slot = 0; slot < 4; slot++)
                    if (target_active[slot]) begin
                        seen_types[fruit_type[2*slot +: 2]] = 1;
                        if (game.vx[slot] < -16 || game.vx[slot] > 16 ||
                            (game.vx[slot] > -6 && game.vx[slot] < 6))
                            $fatal(1,"Horizontal speed outside the requested range.");
                    end
                if (wave < 8) begin
                    @(negedge clk); game.delay_frames = 63;
                    while (target_active != 0) begin
                        previous_x = target_x;
                        previous_y = target_y;
                        previous_mask = target_active;
                        step_frame();
                        for (integer slot = 0; slot < 4; slot++) begin
                            if (target_active[slot] && previous_mask[slot]) begin
                                if (previous_x[10*slot +: 10] == target_x[10*slot +: 10] &&
                                    previous_y[9*slot +: 9] == target_y[9*slot +: 9])
                                    $fatal(1,"Visible fruit stalled within an arc.");
                                for (integer other = 0; other < slot; other++)
                                    if (target_active[other] &&
                                        int'(target_x[10*slot +: 10]) - int'(target_x[10*other +: 10]) < 60 &&
                                        int'(target_x[10*other +: 10]) - int'(target_x[10*slot +: 10]) < 60)
                                        $fatal(1,"Batch lanes overlapped during flight.");
                            end
                            if (previous_mask[slot] && !target_active[slot] &&
                                previous_y[9*slot +: 9] < 450)
                                $fatal(1,"A fruit exited sideways rather than landing.");
                        end
                    end
                end else clear_wave();
            end
            if (!(&seen_sizes) || !(&seen_types) || !different_x || !different_vy)
                $fatal(1,"Expected all group sizes and varying origins and speeds.");
        end
        set_targets(3'b001, 0);
        game.velocity[0] = -2;
        game.vx[0] = 16;
        step_frame();
        if (game.velocity[0] != 1 || target_x[9:0] != 104)
            $fatal(1,"Expected near-apex gravity and uninterrupted horizontal motion.");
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
        // Each camera sample becomes the cursor position on the next VGA tick.
        sample(0,0); sample(1,100); sample(1,101,201);
        if (game.cursor_x != 101 || game.cursor_y != 201)
            $fatal(1,"The cursor must track one-pixel motion.");
        sample(1,110);
        if (game.cursor_x != 110 || game.cursor_y != 200)
            $fatal(1,"The cursor must move directly to the sample.");
        step_frame();
        if (game.cursor_x != 110 || game.cursor_y != 200)
            $fatal(1,"The cursor must hold its position between samples.");
        sample(1,160);
        if (game.cursor_x != 160) $fatal(1,"Fast swipe introduced cursor lag.");
        sample(0,0);
        if (game.cursor_visible || game.trail_valid != 0) $fatal(1,"Lost hand should hide immediately.");

        set_targets(4'b0001, 0);
        game.fruit_type[1:0] = 0;
        sample(1,80); sample(1,88);
        if (game.cursor_x != 88 || target_active[0])
            $fatal(1,"The displayed swipe should reach and cut the cherry on the same tick.");
        sample(0,0);
        if (score != 12'h003 || game.cut_award[1:0] != 3 || game.cut_style[1:0] != 0)
            $fatal(1,"Cherry should score three points and retain its cut style.");

        set_targets(4'b0001, 0);
        game.fruit_type[1:0] = 0;
        sample(1,50,224); sample(1,150,224);
        if (!target_active[0]) $fatal(1,"A cherry was cut outside its small hitbox.");
        sample(0,0);
        set_targets(4'b0001, 0);
        game.fruit_type[1:0] = 2;
        sample(1,50,224); sample(1,150,224);
        if (target_active[0]) $fatal(1,"The same line should hit the large fruit.");
        sample(0,0);
        if (score != 12'h004) $fatal(1,"Large fruit should score one point.");
        $display("PASS mode lock, fruit waves, Classic misses and bombs, Arcade strokes and scoring, Zen and separate bests");
        $finish;
    end

    initial begin
        #1_000_000;
        $fatal(1,"Game test timed out.");
    end
endmodule
