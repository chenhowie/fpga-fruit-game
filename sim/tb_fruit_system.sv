`timescale 1ns/1ps
module tb_fruit_system;
    import fruit_rules::*;
    reg clk = 0;
    always #5 clk = !clk;

    reg [2:0] arc_profile = 0;
    reg [6:0] arc_age = 0;
    reg signed [4:0] arc_drift = 0;
    wire signed [11:0] arc_x;
    wire [8:0] arc_y;
    wire arc_falling;
    fruit_arc arc (.profile(arc_profile), .age(arc_age), .apex_x(10'd320),
                   .drift_q2(arc_drift), .x(arc_x), .y(arc_y), .falling(arc_falling));

    reg frame_tick = 0, start = 0, playing = 0, pause = 0, ending = 0;
    reg [1:0] mode = 0;
    reg [2:0] free_slots = 4;
    wire launch, hazard;
    wire [9:0] apex_x;
    wire [2:0] profile;
    wire signed [4:0] drift;
    wire [1:0] kind;
    fruit_spawner #(.SIM_SEED(32'hfe124909)) spawn (
        .clk(clk), .frame_tick(frame_tick), .start_round(start), .playing(playing),
        .paused(pause), .end_round(ending), .rush(1'b0), .finale(1'b0), .mode(mode), .free_slots(free_slots),
        .launch_valid(launch), .launch_apex_x(apex_x), .launch_profile(profile),
        .launch_drift_q2(drift), .launch_kind(kind), .launch_bomb(hazard)
    );

    wire combo_horizontal, combo_diagonal;
    fruit_combo_trial #(.SEED(32'h489f0306)) horizontal (.clk(clk), .done(combo_horizontal));
    fruit_combo_trial #(.SEED(32'h489f0346), .REVERSE(1)) diagonal (.clk(clk), .done(combo_diagonal));

    function automatic real peak_time(input [2:0] code);
        peak_time = (real'(flight_steps(code)) + 0.5) * $ln(0.7 / 0.4) / 0.3;
    endfunction

    function automatic real phase(input [2:0] code, input integer age);
        real apex_time, half_flight;
        begin
            half_flight = real'(flight_steps(code)) + 0.5;
            apex_time = peak_time(code);
            phase = age <= apex_time ? half_flight * 0.7 / 0.3 * (1.0 - $exp(-0.3 * age / half_flight)) :
                    half_flight * (1.0 + 0.4 / 0.3 * ($exp(0.3 * (age - apex_time) / half_flight) - 1.0));
        end
    endfunction

    function automatic integer expected_y(input [2:0] code, input integer age);
        real u, y;
        begin
            u = phase(code,age);
            y = 510 + 414.0 / (28.5**2) * u * (u - 2.0 * real'(flight_steps(code)) - 1.0);
            expected_y = y >= 511.0 ? 511 : $rtoi($floor(y + 1e-9));
        end
    endfunction

    function automatic integer flight_duration(input [2:0] code, input [1:0] style, input is_bomb);
        integer tick_at_exit;
        begin
            tick_at_exit = $rtoi($ceil(peak_time(code)));
            while (expected_y(code,tick_at_exit) < 480 + body_radius(style,is_bomb))
                tick_at_exit++;
            flight_duration = tick_at_exit;
        end
    endfunction

    task automatic check_arcs;
        integer min_y, closest_age, x_golden, x_error;
        for (integer code = 0; code < 6; code++) begin
            arc_profile = 3'(code);
            min_y = 510;
            closest_age = 0;
            for (integer a = 0; a <= $rtoi($ceil(2 * peak_time(3'(code)))); a++) begin
                arc_age = 7'(a);
                for (integer speed = -8; speed <= 8; speed++) begin
                    arc_drift = 5'(speed);
                    #1;
                    x_golden = $rtoi($floor(320 + (phase(3'(code),a) - real'(flight_steps(3'(code)))) * speed / 4));
                    x_error = int'(arc_x) - x_golden;
                    if (x_error < -1 || x_error > 1 || arc_y !== 9'(expected_y(3'(code),a)) ||
                        arc_falling !== (a > peak_time(3'(code))))
                        $fatal(1,"Profile %d age %d drift %d wanted X=%d Y=%d, got %d,%d",
                               code,a,speed,x_golden,expected_y(3'(code),a),arc_x,arc_y);
                end
                if (int'(arc_y) < min_y) begin
                    min_y = int'(arc_y);
                    closest_age = a;
                end
                if (arc_y < 96) $fatal(1,"A fruit flew above the agreed height.");
            end
            if ((code == 5 && min_y != 96) || real'(closest_age) < peak_time(3'(code)) - 4.0)
                $fatal(1,"Wrong highest point or approach to apex for profile %d.",code);
        end
        $display("PASS all six slowed flight profiles against independent position equations, highest Y=96");
    endtask

    task automatic tick;
        @(negedge clk); frame_tick = 1;
        @(negedge clk); frame_tick = 0;
    endtask

    task automatic run_groups(input [1:0] round_mode);
        integer launches, groups, index, first_tick, last_launch, last_gap, overlap_groups, danger_groups;
        integer prior, older, current_pattern, planned_size, window, local_time, next_hazard, fruits_since_bomb;
        integer expiration [0:3];
        integer duration, first_x, final_x;
        integer opposing_pairs;
        reg pair_left;
        reg fruit_on_left;
        reg [31:0] held_prng;
        reg [5:0] held_wait;
        reg [1:0] held_index;
        reg [4:0] seen_patterns;
        reg [2:0] seen_types;

        mode = round_mode;
        start = 1; tick(); start = 0; playing = 1;
        next_hazard = int'(spawn.classic_limit);
        launches = 0; groups = 0; first_tick = 0; last_launch = 0; last_gap = 0;
        overlap_groups = 0; danger_groups = 0; prior = -1; older = -1;
        opposing_pairs = 0;
        fruits_since_bomb = 0;
        seen_patterns = 0; seen_types = 0;
        for (integer slot = 0; slot < 4; slot++) expiration[slot] = 0;
        local_time = 0;

        while (groups < 150) begin
            local_time++;
            free_slots = 0;
            for (integer slot = 0; slot < 4; slot++)
                if (expiration[slot] < local_time) free_slots++;
            #1;
            if (launch) begin
                index = int'(spawn.launch_index);
                current_pattern = int'(spawn.pattern);
                planned_size = int'(spawn.group_size);
                if (launches == 0 && local_time != 20)
                    $fatal(1,"The opening delay should be 20 frames.");
                launches++;
                if (index == 0) begin
                    if (free_slots < planned_size || local_time - last_launch < last_gap)
                        $fatal(1,"Insufficient capacity or gap at the first launch.");
                    if (free_slots < 4) overlap_groups++;
                    if (current_pattern == prior && (prior == 3 || prior == older))
                        $fatal(1,"The repeat guard allowed a repetitive group.");
                    if (round_mode == CLASSIC && (current_pattern == 4) != (fruits_since_bomb >= next_hazard))
                        $fatal(1,"Classic bomb group did not follow its fruit-count threshold.");
                    if (round_mode == ARCADE && (current_pattern == 4) != (groups % 3 == 2))
                        $fatal(1,"Every third Arcade group must be a bomb group.");
                    if (round_mode == ZEN && current_pattern == 4)
                        $fatal(1,"Zen planned a bomb.");
                    if (current_pattern == 4) begin
                        if (free_slots != 4) $fatal(1,"Bomb group must begin with an empty field.");
                        danger_groups++;
                        fruit_on_left = apex_x < 320;
                    end
                    if (current_pattern < 4 && planned_size != current_pattern + 1)
                        $fatal(1,"Wrong number of fruits in a group.");
                    if (current_pattern == 4 && planned_size != 2 && planned_size != 3)
                        $fatal(1,"Bomb group must contain one or two fruits.");
                    seen_patterns[current_pattern] = 1;
                    first_tick = local_time;
                end
                if (hazard !== (current_pattern == 4 && index == 1))
                    $fatal(1,"A bomb appeared outside its reserved position.");
                if (current_pattern == 1 && (drift == 12 || drift == -12)) begin
                    if (index == 0) begin
                        opposing_pairs++;
                        pair_left = drift > 0;
                    end else if (pair_left == (drift > 0) || apex_x < 312 || apex_x > 328)
                        $fatal(1,"Crossing fruit must launch toward opposite sides of center.");
                end
                if (hazard) begin
                    fruits_since_bomb = 0;
                    next_hazard = int'(spawn.classic_limit);
                end else begin
                    fruits_since_bomb++;
                    seen_types[kind] = 1;
                end
                window = local_time - first_tick;
                if (index != 0) begin
                    case (current_pattern)
                        1: if (window < 7 || window > 14) $fatal(1,"Pair did not launch 7–14 frames apart.");
                        2: if (window != 3 * index) $fatal(1,"Combo should launch every three frames.");
                        3: if ((index == 1 && (window < 6 || window > 10)) ||
                               (index == 2 && (window < 16 || window > 22)) ||
                               (index == 3 && (window < 28 || window > 36)))
                            $fatal(1,"Scatter launch did not fit the position's window.");
                        4: if ((index == 1 && window != 6 && window != 9) || (index == 2 && window != 14))
                            $fatal(1,"Unexpected launch spacing for the bomb group.");
                    endcase
                end
                if (int'(apex_x) < 96 || int'(apex_x) > 544 || drift == 0)
                    $fatal(1,"Unexpected flight heading.");
                duration = flight_duration(profile,kind,hazard);
                if (current_pattern == 4) begin
                    // X is monotonic throughout a flight. Its endpoints bound the entire path.
                    first_x = $rtoi($floor(real'(apex_x) - real'(flight_steps(profile)) * int'(drift) / 4));
                    final_x = $rtoi($floor(real'(apex_x) +
                        (phase(profile,duration - 1) - real'(flight_steps(profile))) * int'(drift) / 4));
                    if ((fruit_on_left ^ hazard) ? (first_x > 270 || final_x > 270) :
                                                   (first_x < 369 || final_x < 369))
                        $fatal(1,"Bomb and fruit paths did not stay in separate lanes.");
                end
                for (integer slot = 3; slot >= 0; slot--)
                    if (expiration[slot] < local_time) index = slot;
                expiration[index] = local_time + duration;
                if (int'(spawn.launch_index) + 1 == planned_size) begin
                    groups++;
                    older = prior; prior = current_pattern;
                    last_launch = local_time;
                    last_gap = int'(spawn.group_gap);
                    if ((round_mode == CLASSIC && (last_gap < 20 || last_gap > 40)) ||
                        (round_mode == ARCADE && (last_gap < 12 || last_gap > 28)) ||
                        (round_mode == ZEN && (last_gap < 24 || last_gap > 44)))
                        $fatal(1,"Gap does not match the mode.");
                end
            end
            tick();
            if (local_time == 28) begin
                held_prng = spawn.random_bits;
                held_wait = spawn.wait_frames;
                held_index = spawn.launch_index;
                pause = 1;
                repeat (15) tick();
                if (launch || held_prng != spawn.random_bits || held_wait != spawn.wait_frames ||
                    held_index != spawn.launch_index)
                    $fatal(1,"Paused spawner changed its schedule.");
                pause = 0;
            end
            if (local_time > 30000) $fatal(1,"Spawner stopped making progress.");
        end
        if (!(&seen_types) || !(&seen_patterns[3:0]) || overlap_groups == 0 || opposing_pairs == 0 ||
            (round_mode == ARCADE && danger_groups != 50) ||
            (round_mode == CLASSIC && danger_groups == 0) ||
            (round_mode == ZEN && danger_groups != 0))
            $fatal(1,"Mode %d did not exhibit its expected mix of launches.",round_mode);
        ending = 1; tick(); ending = 0; playing = 0;
        if (spawn.planned) $fatal(1,"Round end left a pending group.");
        $display("PASS mode %d: %d groups, %d overlapping, %d bomb groups",round_mode,groups,overlap_groups,danger_groups);
    endtask

    initial begin
        check_arcs();
        run_groups(CLASSIC);
        run_groups(ARCADE);
        run_groups(ZEN);
        wait(combo_horizontal && combo_diagonal);
        $finish;
    end

    initial begin
        #2_000_000;
        $fatal(1,"Fruit system test timed out.");
    end
endmodule

module fruit_combo_trial #(parameter [31:0] SEED = 1, parameter REVERSE = 0) (
    input wire clk,
    output reg done = 0
);
    import fruit_rules::*;
    reg tick = 0, start = 0, valid = 0, present = 0;
    reg [9:0] x = 0;
    reg [8:0] y = 0;
    wire [3:0] targets, combo_count;
    wire [39:0] centers_x;
    wire [35:0] centers_y;
    wire [7:0] kinds;
    wire [11:0] score;
    integer frame_number = 0;
    fruit_game #(.SIM_SEED(SEED)) game (
        .clk(clk), .frame_tick(tick), .start_button(start), .pause_round(1'b0), .mode_switch(fruit_rules::ARCADE),
        .saved_best_valid(1'b0), .saved_best(36'd0), .sample_valid(valid), .sample_present(present), .sample_x(x), .sample_y(y),
        .target_active(targets), .target_x(centers_x), .target_y(centers_y),
        .fruit_type(kinds), .score(score), .combo_count(combo_count)
    );

    task automatic frame;
        @(negedge clk); tick = 1;
        @(negedge clk); tick = 0;
        frame_number++;
    endtask

    task automatic camera_sample(input on_screen, input integer px, input integer py);
        @(negedge clk);
        valid = 1; present = on_screen; x = 10'(px); y = 9'(py);
        @(negedge clk); valid = 0;
        frame();
    endtask

    integer left_x, right_x, left_y, right_y, sample_x, sample_y, peak_frame, total_points, height_difference;
    real mean_apex, fraction;
    initial begin
        start = 1; frame(); start = 0; frame_number = 0;
        repeat (26) frame();
        if (targets !== 4'b0111) $fatal(1,"Seed must launch all three members of a combo.");
        mean_apex = 0;
        total_points = 2;
        for (integer slot = 0; slot < 3; slot++) begin
            mean_apex += 20 + 3 * slot + (real'(flight_steps(game.profile[slot])) + 0.5) * $ln(0.7 / 0.4) / 0.3;
            total_points += kinds[2*slot +: 2] == 0 ? 3 : 1;
        end
        peak_frame = $rtoi(mean_apex / 3.0 + 0.5);
        while (frame_number < peak_frame - 4) frame();
        left_x = 640; right_x = 0; left_y = 0; right_y = 0;
        for (integer slot = 0; slot < 3; slot++) begin
            if (int'(centers_x[10*slot +: 10]) < left_x) begin
                left_x = int'(centers_x[10*slot +: 10]);
                left_y = int'(centers_y[9*slot +: 9]);
            end
            if (int'(centers_x[10*slot +: 10]) > right_x) begin
                right_x = int'(centers_x[10*slot +: 10]);
                right_y = int'(centers_y[9*slot +: 9]);
            end
        end
        height_difference = right_y >= left_y ? right_y - left_y : left_y - right_y;
        if ((!REVERSE && height_difference > 12) || (REVERSE && height_difference < 120))
            $fatal(1,"Seed did not generate the expected combo shape.");
        for (integer i = 0; i < 4; i++) begin
            if (i != 0) frame();
            fraction = real'(REVERSE ? 3 - i : i) / 3.0;
            sample_x = left_x - 34 + $rtoi(fraction * (right_x - left_x + 68));
            sample_y = left_y + (sample_x - left_x) * (right_y - left_y) / (right_x - left_x);
            camera_sample(1,sample_x,sample_y);
        end
        if (targets[2:0] != 0) $fatal(1,"The 30 fps swipe did not hit every combo fruit.");
        camera_sample(0,0,0);
        if (combo_count != 3 || score != 12'(total_points))
            $fatal(1,"The 30 fps swipe did not settle a three-fruit combo.");
        done = 1;
        if (REVERSE) $display("PASS diagonal 30 fps live combo");
        else $display("PASS horizontal 30 fps live combo");
    end
endmodule
