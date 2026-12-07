`timescale 1ns/1ps
module tb_fruit_features;
    import fruit_rules::*;
    reg clk = 0;
    always #5 clk = !clk;
    reg tick = 0, start = 0, pause = 0, valid = 0, present = 0, load = 0;
    reg [1:0] selection = 1;
    reg [9:0] x = 0;
    wire playing, over, shield, rush, hurry;
    wire [3:0] targets, rain, max_combo;
    wire [7:0] freeze;
    wire [8:0] multiplier;
    wire [6:0] seconds;
    wire [1:0] lives;
    wire [11:0] score, best;
    wire [35:0] counts, best_values;
    reg [3:0] fixture_expired = 0;

    fruit_game #(.SIM_SEED(32'hfe124909)) game (
        .clk(clk), .frame_tick(tick), .start_button(start), .pause_round(pause),
        .mode_switch(selection), .sample_valid(valid), .sample_present(present),
        .sample_x(x), .sample_y(9'd200), .saved_best_valid(load),
        .saved_best({12'h025,12'h019,12'h012}), .best_table(best_values),
        .playing(playing), .game_over(over), .target_active(targets),
        .freeze_frames(freeze), .double_frames(multiplier), .rain_left(rain),
        .shield(shield), .rush(rush), .rush_tick(hurry), .remaining_time(seconds),
        .result_counts(counts), .result_combo(max_combo), .lives(lives), .score(score), .best(best)
    );

    task automatic frame;
        @(negedge clk); tick = 1;
        @(negedge clk); tick = 0;
    endtask

    task automatic sample(input bit hand, input [9:0] px);
        @(negedge clk); present = hand; x = px; valid = 1;
        @(negedge clk); valid = 0;
        frame();
    endtask

    task automatic cut(input [9:0] from, to);
        sample(0,0);
        sample(1,from);
        sample(1,to);
    endtask

    task automatic targets_at_rest(input [3:0] active, hazards, input [2:0] power);
        @(negedge clk);
        force game.launch_valid = 0;
        force game.expired = fixture_expired;
        force game.next_x[0] = 100; force game.next_height[0] = 200;
        force game.next_x[1] = 200; force game.next_height[1] = 200;
        force game.next_x[2] = 300; force game.next_height[2] = 200;
        force game.next_x[3] = 400; force game.next_height[3] = 200;
        game.target_active = active;
        game.bomb = hazards;
        game.fruit_type = 8'h55;
        game.target_power = {9'd0,power};
        for (integer slot = 0; slot < 4; slot++) begin
            game.position_x[slot] = 10'(100 + slot * 100);
            game.height[slot] = 200;
            game.age[slot] = 0;
        end
    endtask

    task automatic resume_motion;
        release game.expired;
        release game.next_x[0]; release game.next_height[0];
        release game.next_x[1]; release game.next_height[1];
        release game.next_x[2]; release game.next_height[2];
        release game.next_x[3]; release game.next_height[3];
    endtask

    integer launches, before_score, chirps, combo_launches;
    reg last_right;
    reg [5:0] seen_powers;
    reg [5:0] frame_at_freeze;
    initial begin
        @(negedge clk); load = 1;
        @(negedge clk); load = 0;
        if (best_values !== {12'h025,12'h019,12'h012}) $fatal(1,"Loaded bests were not applied.");
        start = 1; frame(); start = 0;
        if (best != 12'h019) $fatal(1,"Arcade didn't select its restored best.");

        targets_at_rest(4'b0011,0,POWER_ICE);
        cut(50,140);
        if (freeze != 120 || targets != 4'b0010) $fatal(1,"Ice fruit must freeze for 120 frames.");
        frame_at_freeze = game.second_frames;
        repeat (10) frame();
        pause = 1; repeat (6) frame(); pause = 0;
        if (freeze != 110 || game.second_frames != frame_at_freeze || game.age[1] > 3)
            $fatal(1,"Ice did not stop the timer and fruit, or its duration ran during hand pause.");
        sample(1,150); sample(1,240); sample(0,0);
        if (targets != 0 || score != 12'h002) $fatal(1,"Frozen fruit must still be sliceable.");
        while (freeze != 0) frame();
        frame();
        if (game.second_frames != frame_at_freeze + 1'b1) $fatal(1,"Timer failed to thaw.");

        targets_at_rest(1,0,POWER_DOUBLE);
        cut(50,150); sample(0,0);
        if (multiplier != 299 || score != 12'h003) $fatal(1,"Double fruit must start a five-second multiplier.");
        targets_at_rest(1,0,POWER_GOLD);
        cut(50,150);
        if (game.cut_award[5 * (int'(game.effect_head)-1) +: 5] != 20)
            $fatal(1,"Gold's doubled award must reach its score popup.");
        sample(0,0);
        if (score != 12'h023) $fatal(1,"The doubled gold fruit must add 20 points.");

        targets_at_rest(1,0,POWER_RAIN);
        cut(50,150);
        resume_motion();
        if (rain != 10) $fatal(1,"Rain must enqueue ten fruit.");
        launches = 0; last_right = 0;
        repeat (420) begin
            if (game.launch_rain) begin
                if ((launches != 0 && last_right == game.spawn_drift[4]) || (&targets))
                    $fatal(1,"Rain must alternate sides and respect the four-slot cap.");
                last_right = game.spawn_drift[4];
                launches++;
            end
            frame();
        end
        if (launches != 10 || rain != 0) $fatal(1,"Wrong number of rain fruit.");

        targets_at_rest(4'b1111,0,POWER_NONE);
        before_score = int'(game.score_value);
        cut(50,450); sample(0,0);
        if (int'(game.score_value) != before_score + 8 || max_combo != 4)
            $fatal(1,"Four fruit must earn +4, recorded in the results.");
        if (counts[11:0] != 12'h009) $fatal(1,"Round hit count was incorrect: %h",counts[11:0]);

        @(negedge clk);
        resume_motion(); release game.launch_valid;
        game.remaining_time = 4;
        game.second_frames = 0;
        if (!rush) #1;
        if (!rush) $fatal(1,"Arcade must enter rush in the final seconds.");
        chirps = 0; combo_launches = 0; launches = 0;
        repeat (240) begin
            if (game.finale_launch) launches++;
            if (game.launch_valid) combo_launches++;
            frame();
            if (hurry) chirps++;
        end
        if (!over || launches != 1 || combo_launches != 3 || chirps < 6)
            $fatal(1,"Finale should emit one triple, with urgent time cues.");
        if (best <= 12'h019) $fatal(1,"A higher Arcade score must update the restored best.");

        selection = 0; start = 1; frame(); start = 0;
        targets_at_rest(1,0,POWER_SHIELD);
        cut(50,150); sample(0,0);
        if (!shield) $fatal(1,"The shield fruit must grant protection.");
        targets_at_rest(1,0,POWER_NONE);
        fixture_expired = 1; frame(); fixture_expired = 0;
        if (shield || lives != 3) $fatal(1,"A shield must absorb a miss exactly once.");
        targets_at_rest(1,0,POWER_SHIELD);
        cut(50,150); sample(0,0);
        targets_at_rest(1,1,POWER_NONE);
        cut(50,150); sample(0,0);
        if (!playing || shield || counts[35:12] != {12'h001,12'h001})
            $fatal(1,"The shield must absorb the first bomb and record the hit.");
        targets_at_rest(1,1,POWER_NONE);
        cut(50,150);
        if (!over) $fatal(1,"A bomb after the shield is consumed must end Classic.");
        resume_motion(); release game.launch_valid;
        selection = 1; start = 1; frame(); start = 0;
        seen_powers = 0;
        repeat (3000) begin
            if (game.launch_valid && !game.launch_bomb)
                seen_powers[game.spawn_power] = 1;
            frame();
        end
        if ((seen_powers & 6'b111110) != 6'b101110)
            $fatal(1,"Expected the four Arcade power fruits through the live spawner.");
        $display("PASS freeze, double, gold, left/right rain, rush finale, tiered combo, stats and shield");
        $finish;
    end

    initial begin
        #150000;
        $fatal(1,"Fruit features test timed out.");
    end
endmodule
