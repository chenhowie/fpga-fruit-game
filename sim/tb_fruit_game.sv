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

    reg [3:0] fixture_expired = 0;
    reg saved_valid = 0;
    reg [35:0] saved_scores = 0;

    fruit_game #(.SIM_SEED(32'h489f0351)) game (
        .clk(clk), .frame_tick(tick), .start_button(start), .pause_round(1'b0), .mode_switch(mode_switch),
        .saved_best_valid(saved_valid), .saved_best(saved_scores), .sample_valid(sample_valid), .sample_present(sample_present), .sample_x(sample_x), .sample_y(sample_y),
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
        release game.launch_valid;
        release game.expired;
        release game.next_x[0]; release game.next_height[0];
        release game.next_x[1]; release game.next_height[1];
        release game.next_x[2]; release game.next_height[2];
        release game.next_x[3]; release game.next_height[3];
        mode_switch = selection;
        start = 1; step_frame();
        start = 0;
    endtask

    task automatic set_targets(input [3:0] mask, input [3:0] hazards);
        @(negedge clk);
        game.target_active = mask;
        game.bomb = hazards;
        game.fruit_type = 8'h55;
        game.target_power = 0;
        // Isolate scoring and collision from the independently verified spawner.
        fixture_expired = 0;
        force game.expired = fixture_expired;
        force game.launch_valid = 0;
        force game.next_x[0] = 100; force game.next_height[0] = 200;
        force game.next_x[1] = 200; force game.next_height[1] = 200;
        force game.next_x[2] = 300; force game.next_height[2] = 200;
        force game.next_x[3] = 400; force game.next_height[3] = 200;
        for (integer slot = 0; slot < 4; slot = slot + 1) begin
            game.position_x[slot] = 10'(100 + 100 * slot);
            game.height[slot] = 200;
            game.age[slot] = 0;
        end
    endtask

    task automatic expire(input [3:0] mask);
        @(negedge clk);
        fixture_expired = mask;
        step_frame();
        fixture_expired = 0;
    endtask

    task automatic descending_cherry;
        set_targets(4'b0001,0);
        release game.expired;
        release game.next_x[0];
        release game.next_height[0];
        game.fruit_type[1:0] = 0;
        game.profile[0] = fruit_rules::FLIGHT_28;
        game.age[0] = 104;
        game.height[0] = 464;
        game.apex_x[0] = 100;
        game.drift_q2[0] = 0;
    endtask

    task automatic check_swipe_angle(
        input [9:0] from_x, to_x, input [8:0] from_y, to_y, input [6:0] direction
    );
        reg [2:0] effect;
        set_targets(4'b0001,0);
        effect = game.effect_head;
        sample(0,0);
        sample(1,from_x,from_y);
        sample(1,to_x,to_y);
        if (target_active[0] || game.cut_direction[7*effect +: 7] !== direction)
            $fatal(1,"Hit effect angle expected %0d, got %0d",direction,game.cut_direction[7*effect +: 7]);
    endtask

    initial begin
        mode_switch = 1; #1;
        if (playing || mode != 1) $fatal(1,"The idle screen must show the selected mode.");
        start_round(0);
        if (mode != 0 || lives != 3 || remaining_time != 0) $fatal(1,"Wrong Classic start.");
        repeat (19) step_frame();
        if (target_active != 0) $fatal(1,"First fruit launched before the opening delay.");
        step_frame();
        if (target_active != 1 || bomb[0] || target_y[8:0] != 510)
            $fatal(1,"Classic must launch its first fruit below the screen.");
        step_frame();
        if (target_y[8:0] >= 510) $fatal(1,"Fruit did not move upward after launch.");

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
        set_targets(3'b111, 0);
        sample(1,50); sample(1,140); sample(1,240); sample(1,340);
        if (target_active != 0 || score != 0 || cut_frames == 0)
            $fatal(1,"Cuts should render immediately and score at the end of the stroke.");
        repeat (11) step_frame();
        if (score != 0) $fatal(1,"Stroke settled before the 200 ms inactivity limit.");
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
        set_targets(3'b001, 0);
        sample(0,0); sample(1,50); sample(1,140);
        for (integer move = 1; move <= 17; move++) sample(1,10'(140 + 10*move));
        if (score != 0) $fatal(1,"The 300 ms stroke limit fired early.");
        sample(1,320);
        if (score != 12'h001) $fatal(1,"Continuous movement must settle after 300 ms.");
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
        if (score != 12'h003 || game.cut_award[4:0] != 3 || game.cut_style[1:0] != 0)
            $fatal(1,"Cherry should score three points and retain its cut style.");

        set_targets(4'b0001, 0);
        game.fruit_type[1:0] = 0;
        sample(1,50,227); sample(1,150,227);
        if (!target_active[0]) $fatal(1,"A cherry was cut 27 pixels from center.");
        sample(0,0);
        sample(1,50,226); sample(1,150,226);
        if (target_active[0]) $fatal(1,"A cherry did not register a 26-pixel edge cut.");
        sample(0,0);
        if (score != 12'h006) $fatal(1,"The edge cut must score three points.");
        set_targets(4'b0001, 0);
        game.fruit_type[1:0] = 2;
        sample(1,50,227); sample(1,150,227);
        if (target_active[0]) $fatal(1,"The same line should hit the large fruit.");
        sample(0,0);
        if (score != 12'h007) $fatal(1,"Large fruit should score one point.");

        descending_cherry();
        sample(1,50,470);
        if (!target_active[0] || target_y[8:0] != 483)
            $fatal(1,"A fruit with its center below the screen is still visible.");
        sample(1,150,470);
        sample(0,0);
        if (target_active[0] || lives != 3 || score != 12'h010)
            $fatal(1,"The cut must beat expiration on the same frame.");
        descending_cherry();
        step_frame();
        if (lives != 3 || !target_active[0]) $fatal(1,"A partially visible fruit was counted as missed.");
        step_frame();
        if (lives != 2 || target_active[0]) $fatal(1,"A fallen fruit must count as a single miss.");
        step_frame();
        if (lives != 2) $fatal(1,"The fallen fruit was counted twice.");
        check_swipe_angle(52,148,200,200,7'd0);
        check_swipe_angle(100,100,152,248,7'd64);
        check_swipe_angle(52,148,176,224,7'd8);
        check_swipe_angle(148,52,224,176,7'd8);
        check_swipe_angle(148,52,176,224,7'd40);
        check_swipe_angle(76,124,152,248,7'd72);
        check_swipe_angle(124,76,152,248,7'd104);
        check_swipe_angle(52,148,184,216,7'd5);
        begin : extended_combo
            reg [9:0] before_combo;
            sample(0,0);
            before_combo = game.score_value;
            set_targets(4'b0111,0);
            sample(1,50);
            step_frame(); sample(1,140);
            repeat (4) begin
                step_frame();
                sample(1,140); // The camera still sees a hand during the pause.
            end
            step_frame(); sample(1,240);
            step_frame(); sample(1,340);
            if (target_active != 0 || game.score_value != before_combo)
                $fatal(1,"The extended window must keep all three hits in one stroke.");
            sample(0,0);
            if (game.score_value != before_combo + 10'd5 || !combo_bonus || combo_count != 3)
                $fatal(1,"Three hits separated by a short pause must earn a combo.");
        end
        $display("PASS modes, scoring, swipe angles and doubled combo windows");
        $finish;
    end

    initial begin
        #1_000_000;
        $fatal(1,"Game test timed out.");
    end
endmodule
