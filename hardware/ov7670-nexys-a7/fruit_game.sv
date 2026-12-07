`timescale 1ns/1ps
module fruit_game #(parameter [31:0] SIM_SEED = 0) (
    input wire clk, frame_tick, start_button, pause_round,
    input wire [1:0] mode_switch,
    input wire sample_valid, sample_present,
    input wire [9:0] sample_x,
    input wire [8:0] sample_y,
    input wire saved_best_valid,
    input wire [35:0] saved_best,
    output reg playing = 0, game_over = 0,
    output reg [3:0] target_active = 0, bomb = 0,
    output wire [39:0] target_x,
    output reg [7:0] fruit_type = 0,
    output wire [35:0] target_y,
    output reg cursor_visible = 0,
    output reg [9:0] cursor_x = 0,
    output reg [8:0] cursor_y = 0,
    output reg [39:0] trail_x = 0,
    output reg [35:0] trail_y = 0,
    output reg [3:0] trail_valid = 0, trail_energy = 0,
    output wire [1:0] mode, lives, next_mode,
    output reg [6:0] remaining_time = 0,
    output wire combo_bonus,
    output reg [3:0] combo_count = 0,
    output reg [5:0] bonus_frames = 0,
    output reg [4:0] intro_frames = 0, score_flash = 0,
    output reg new_best = 0,
    output reg [5:0] record_frames = 0,
    output reg [9:0] bomb_x = 0,
    output reg [8:0] bomb_y = 0,
    output reg [4:0] penalty_frames = 0,
    output reg [6:0] penalty_amount = 0,
    output reg [3:0] bomb_flash = 0,
    output reg [79:0] cut_x = 0,
    output reg [71:0] cut_y = 0,
    output reg [39:0] cut_frames = 0,
    output reg [39:0] cut_award = 0,
    output reg [15:0] cut_style = 0,
    output reg [11:0] target_power = 0,
    output reg [7:0] freeze_frames = 0,
    output reg [8:0] double_frames = 0,
    output reg [3:0] rain_left = 0,
    output reg shield = 0,
    output wire rush,
    output reg rush_tick = 0,
    output wire [35:0] best_table,
    output reg [35:0] result_counts = 0,
    output reg [3:0] result_combo = 0,
    output reg [37:0] combo_path = 0,
    output reg [55:0] cut_direction = 0,
    output reg [11:0] score = 0,
    output wire [11:0] best,
    output reg [1:0] sound = 0
);
    import fruit_rules::*;
    localparam [4:0] CUT_DURATION = 24;
    localparam [4:0] STROKE_MAX_FRAMES = 18; // 300 ms at 60 Hz
    localparam [3:0] STROKE_IDLE_FRAMES = 12; // 200 ms at 60 Hz
    reg [1:0] round_mode = CLASSIC, misses_left = 3;
    wire [1:0] selected_mode = mode_switch[1] ? ZEN : mode_switch;
    assign mode = (playing || game_over) ? round_mode : selected_mode;
    assign lives = misses_left;
    assign next_mode = selected_mode;
    reg [11:0] best_classic = 0, best_arcade = 0, best_zen = 0;
    assign best = mode == CLASSIC ? best_classic : mode == ARCADE ? best_arcade : best_zen;
    reg [9:0] score_value = 0;
    reg [5:0] second_frames = 0;
    assign combo_bonus = bonus_frames != 0;
    reg stroke_active = 0;
    reg [4:0] stroke_age = 0;
    reg [3:0] stroke_idle = 0, stroke_fruit = 0;
    reg [2:0] stroke_bombs = 0;
    reg signed [11:0] stroke_dx = 0, stroke_dy = 0;

    reg [2:0] effect_head = 0;
    reg [9:0] position_x [0:3], apex_x [0:3];
    reg [8:0] height [0:3];
    reg [6:0] age [0:3];
    reg [2:0] profile [0:3];
    reg signed [4:0] drift_q2 [0:3];
    wire [8:0] next_height [0:3];
    wire signed [11:0] next_x [0:3];

    reg previous_button = 0;
    reg pending_sample = 0, pending_present = 0, pending_loss = 0;
    reg [9:0] pending_x = 0;
    reg [8:0] pending_y = 0;
    reg [4:0] idle_frames = 0;
    wire signed [11:0] dx = $signed({2'b0,pending_x}) - $signed({2'b0,cursor_x});
    wire signed [11:0] dy = $signed({3'b0,pending_y}) - $signed({3'b0,cursor_y});
    wire [11:0] abs_dx = dx[11] ? -dx : dx;
    wire [11:0] abs_dy = dy[11] ? -dy : dy;
    wire [12:0] speed = {1'b0,abs_dx} + {1'b0,abs_dy};
    wire swipe = !pause_round && pending_sample && pending_present && !pending_loss &&
                 cursor_visible && idle_frames < 6 && speed >= 13'd8;
    wire [3:0] sliced, expired;
    wire frozen = freeze_frames != 0;
    reg [3:0] special_gap = 0, rain_delay = 0;
    reg [1:0] arcade_power = 0;
    reg finale_started = 0;
    reg [18:0] stroke_origin = 0, stroke_tip = 0;
    reg [9:0] total_hits = 0, total_misses = 0, total_bombs = 0;
    assign rush = playing && round_mode == ARCADE && remaining_time <= 10;
    wire finale_due = rush && remaining_time <= 4 && !finale_started;
    wire rain_active = rain_left != 0 && !finale_due && !finale_started;
    assign best_table = {best_zen,best_arcade,best_classic};

    // Store the slope of the hit segment, rounded to sixteenths of its major axis.
    function automatic [4:0] slope_q4(input [11:0] minor, input [11:0] major);
        reg [16:0] remainder, divisor;
        begin
            slope_q4 = 0;
            remainder = {1'b0,minor,4'b0} + {6'b0,major[11:1]};
            for (integer bit_index = 4; bit_index >= 0; bit_index--) begin
                divisor = {5'b0,major} << bit_index;
                if (major != 0 && remainder >= divisor) begin
                    remainder = remainder - divisor;
                    slope_q4[bit_index] = 1;
                end
            end
        end
    endfunction
    wire cut_major_y = abs_dy > abs_dx;
    wire [4:0] swipe_slope = slope_q4(cut_major_y ? abs_dx : abs_dy,cut_major_y ? abs_dy : abs_dx);
    wire [6:0] swipe_direction = {cut_major_y,swipe_slope != 0 && (dx[11] ^ dy[11]),swipe_slope};

    for (genvar slot = 0; slot < 4; slot++) begin : target
        wire [9:0] x = target_x[10*slot +: 10];
        wire [8:0] y = target_y[9*slot +: 9];
        wire [1:0] kind = fruit_type[slot*2 +: 2];
        wire falling;
        fruit_arc trajectory (
            .profile(profile[slot]), .age(age[slot] + 7'd1),
            .apex_x(apex_x[slot]), .drift_q2(drift_q2[slot]),
            .x(next_x[slot]), .y(next_height[slot]), .falling(falling)
        );

        assign target_x[10*slot +: 10] = target_active[slot] ? position_x[slot] : 10'd0;
        assign target_y[9*slot +: 9] = target_active[slot] ? height[slot] : 9'd0;
        wire [9:0] exit_y = 10'd480 + {4'b0,body_radius(kind,bomb[slot])};
        assign expired[slot] = target_active[slot] &&
                               ((falling && {1'b0,next_height[slot]} >= exit_y) ||
                                 next_x[slot] < 0 || next_x[slot] >= 12'sd640);

        wire signed [10:0] radius = $signed({5'b0,hit_radius(kind,bomb[slot])});
        wire signed [12:0] diagonal = $signed({7'b0,hit_diagonal(kind)});
        wire [11:0] long_axis = abs_dx >= abs_dy ? abs_dx : abs_dy;
        wire [11:0] short_axis = abs_dx >= abs_dy ? abs_dy : abs_dx;
        wire [25:0] reach = bomb[slot] ? speed * 26'd44 :
                            kind == 0 ? long_axis * 26'd52 + short_axis * 26'd32 :
                            kind == 1 ? long_axis * 26'd44 + short_axis * 26'd24 :
                                        long_axis * 26'd60 + short_axis * 26'd32;
        wire signed [10:0] left_edge = $signed({1'b0,x}) - radius;
        wire signed [10:0] right_edge = $signed({1'b0,x}) + radius;
        wire signed [10:0] top_edge = $signed({2'b0,y}) - radius;
        wire signed [10:0] bottom_edge = $signed({2'b0,y}) + radius;
        // Separating axis test for a swipe segment against this target's hit box.
        wire signed [12:0] mid_x2 = $signed({3'b0,pending_x}) + $signed({3'b0,cursor_x})
                                  - $signed({2'b0,x,1'b0});
        wire signed [12:0] mid_y2 = $signed({4'b0,pending_y}) + $signed({4'b0,cursor_y})
                                  - $signed({3'b0,y,1'b0});
        wire signed [24:0] cross_x = dx * mid_y2;
        wire signed [24:0] cross_y = dy * mid_x2;
        wire signed [25:0] axis_distance = {cross_x[24],cross_x} - {cross_y[24],cross_y};
        wire [25:0] abs_cross = axis_distance[25] ? -axis_distance : axis_distance;
        wire overlap = ($signed({1'b0,pending_x}) >= left_edge || $signed({1'b0,cursor_x}) >= left_edge) &&
                       ($signed({1'b0,pending_x}) <= right_edge || $signed({1'b0,cursor_x}) <= right_edge) &&
                       ($signed({2'b0,pending_y}) >= top_edge || $signed({2'b0,cursor_y}) >= top_edge) &&
                       ($signed({2'b0,pending_y}) <= bottom_edge || $signed({2'b0,cursor_y}) <= bottom_edge);
        wire signed [12:0] a_x = $signed({3'b0,cursor_x}) - $signed({3'b0,x});
        wire signed [12:0] a_y = $signed({4'b0,cursor_y}) - $signed({4'b0,y});
        wire signed [12:0] b_x = a_x + $signed(dx);
        wire signed [12:0] b_y = a_y + $signed(dy);
        wire signed [12:0] a_plus = a_x + a_y, b_plus = b_x + b_y;
        wire signed [12:0] a_minus = a_x - a_y, b_minus = b_x - b_y;
        wire inside_diagonals =
            (a_plus <= diagonal || b_plus <= diagonal) &&
            (a_plus >= -diagonal || b_plus >= -diagonal) &&
            (a_minus <= diagonal || b_minus <= diagonal) &&
            (a_minus >= -diagonal || b_minus >= -diagonal);
        assign sliced[slot] = target_active[slot] && swipe && overlap &&
                              (bomb[slot] || inside_diagonals) && abs_cross <= reach;
    end

    function automatic [2:0] count_targets(input [3:0] mask);
        count_targets = {2'b0,mask[0]} + {2'b0,mask[1]} + {2'b0,mask[2]} + {2'b0,mask[3]};
    endfunction
    wire [3:0] fruit_hits = sliced & ~bomb;
    wire [2:0] fruit_count = count_targets(fruit_hits);
    wire [2:0] bomb_count = count_targets(sliced & bomb);
    wire bomb_hit = bomb_count != 0;
    wire [2:0] missed = frozen ? 3'd0 : count_targets(expired & ~bomb & ~sliced);
    wire [3:0] ice_hits, double_hits, rain_hits, shield_hits;
    wire [19:0] awards;
    for (genvar slot = 0; slot < 4; slot++) begin : fruit_awards
        wire [2:0] power = target_power[3*slot +: 3];
        wire [4:0] base_points = power == POWER_GOLD ? 5'd10 : fruit_type[2*slot +: 2] == 0 ? 5'd3 : 5'd1;
        assign awards[5*slot +: 5] = fruit_hits[slot] ? (double_frames != 0 ? base_points << 1 : base_points) : 5'd0;
        assign ice_hits[slot] = fruit_hits[slot] && power == POWER_ICE;
        assign double_hits[slot] = fruit_hits[slot] && power == POWER_DOUBLE;
        assign rain_hits[slot] = fruit_hits[slot] && power == POWER_RAIN;
        assign shield_hits[slot] = fruit_hits[slot] && power == POWER_SHIELD;
    end
    wire shield_ready = round_mode == CLASSIC && (shield || |shield_hits);
    wire block_bomb = shield_ready && bomb_hit;
    wire block_miss = shield_ready && !bomb_hit && missed != 0;
    wire [2:0] missed_unblocked = missed - {2'b0,block_miss};
    wire [1:0] lives_after = missed_unblocked >= {1'b0,misses_left} ? 2'd0 :
                             misses_left - missed_unblocked[1:0];
    wire [6:0] frame_points = {2'b0,awards[4:0]} + {2'b0,awards[9:5]} +
                              {2'b0,awards[14:10]} + {2'b0,awards[19:15]};
    reg [7:0] stroke_points = 0;
    wire second_tick = second_frames == 59;
    wire round_ends = !pause_round &&
                      (round_mode == CLASSIC ? ((bomb_hit && !block_bomb) || lives_after == 0) :
                       (!frozen && second_tick && remaining_time == 1));

    wire signed [23:0] direction_x = dx * stroke_dx;
    wire signed [23:0] direction_y = dy * stroke_dy;
    wire signed [24:0] direction_dot = {direction_x[23],direction_x} + {direction_y[23],direction_y};
    wire close_previous = stroke_active &&
                          (pause_round || pending_loss || stroke_age == STROKE_MAX_FRAMES ||
                           stroke_idle == STROKE_IDLE_FRAMES - 1'b1 ||
                           (swipe && direction_dot < 0));
    wire [3:0] current_fruit = (close_previous ? 4'd0 : stroke_fruit) + {1'b0,fruit_count};
    wire [2:0] current_bombs = (close_previous ? 3'd0 : stroke_bombs) + bomb_count;
    wire [7:0] current_points = (close_previous ? 8'd0 : stroke_points) + {1'b0,frame_points};
    wire previous_combo = close_previous && stroke_fruit >= 3 && stroke_bombs == 0;
    wire final_combo = round_ends && current_fruit >= 3 && current_bombs == 0;
    wire [3:0] settled_bombs = (close_previous ? {1'b0,stroke_bombs} : 4'd0) +
                               (round_ends ? {1'b0,current_bombs} : 4'd0);

    function automatic [9:0] settle_stroke(
        input [9:0] current_score,
        input [3:0] fruits,
        input [7:0] points,
        input [2:0] bombs,
        input arcade
    );
        reg signed [11:0] total;
        begin
            total = $signed({2'b0,current_score}) + $signed({4'b0,points}) +
                    (bombs != 0 ? 12'sd0 : fruits >= 4 ? 12'sd4 : fruits == 3 ? 12'sd2 : 12'sd0) -
                    (arcade ? $signed({6'b0,bombs,3'b0}) : 12'sd0);
            settle_stroke = total < 0 ? 10'd0 : total > 999 ? 10'd999 : total[9:0];
        end
    endfunction

    function automatic [11:0] encode_score(input [9:0] value);
        reg [11:0] digits;
        begin
            digits = 0;
            for (integer bit_index = 9; bit_index >= 0; bit_index = bit_index - 1) begin
                if (digits[3:0] >= 5) digits[3:0] = digits[3:0] + 4'd3;
                if (digits[7:4] >= 5) digits[7:4] = digits[7:4] + 4'd3;
                if (digits[11:8] >= 5) digits[11:8] = digits[11:8] + 4'd3;
                digits = {digits[10:0],value[bit_index]};
            end
            encode_score = digits;
        end
    endfunction

    function automatic [9:0] add_to_count(input [9:0] old_count, input [2:0] amount);
        reg [10:0] total;
        begin
            total = {1'b0,old_count} + {8'b0,amount};
            add_to_count = total > 999 ? 10'd999 : total[9:0];
        end
    endfunction

    // Keep the decimal conversion off the VGA pixel path.
    always @(posedge clk)
        result_counts <= {encode_score(total_bombs),encode_score(total_misses),encode_score(total_hits)};
    wire [9:0] after_previous = close_previous ?
        settle_stroke(score_value,stroke_fruit,stroke_points,stroke_bombs,round_mode == ARCADE) : score_value;
    wire [9:0] score_after = round_ends ?
        settle_stroke(after_previous,current_fruit,current_points,current_bombs,round_mode == ARCADE) : after_previous;
    wire [11:0] score_digits = encode_score(score_after);

    reg [11:0] effect_destinations;
    reg [2:0] effect_head_after;
    always @* begin
        effect_destinations = 0;
        effect_head_after = effect_head;
        for (integer slot = 0; slot < 4; slot = slot + 1) begin
            if (fruit_hits[slot]) begin
                effect_destinations[3*slot +: 3] = effect_head_after;
                effect_head_after = effect_head_after + 1'b1;
            end
        end
    end

    wire start_round = !playing && start_button && !previous_button;
    wire [1:0] free_slot = !target_active[0] ? 2'd0 : !target_active[1] ? 2'd1 :
                           !target_active[2] ? 2'd2 : 2'd3;
    wire launch_valid, launch_bomb, finale_launch;
    wire [9:0] launch_apex_x;
    wire [2:0] launch_profile;
    wire signed [4:0] launch_drift_q2;
    wire [1:0] launch_kind;
    wire launch_rain = playing && !pause_round && !frozen && !round_ends && rain_active &&
                       rain_delay == 0 && !(&target_active);
    wire spawn_target = launch_valid || launch_rain;
    wire [9:0] rain_offset = 10'd130 + {4'b0,rain_left[2:1],4'b0};
    wire [9:0] spawn_apex_x = launch_rain ? (rain_left[0] ? rain_offset : 10'd639 - rain_offset) : launch_apex_x;
    wire [2:0] spawn_profile = launch_rain ? FLIGHT_24 + {1'b0,rain_left[2:1]} : launch_profile;
    wire signed [4:0] spawn_drift = launch_rain ? (rain_left[0] ? 5'sd15 : -5'sd15) : launch_drift_q2;
    wire [1:0] spawn_kind = launch_rain ? (rain_left[1:0] == 3 ? 2'd1 : rain_left[1:0]) : launch_kind;
    wire [2:0] selected_power = arcade_power == 0 ? POWER_ICE : arcade_power == 1 ? POWER_DOUBLE :
                                arcade_power == 2 ? POWER_RAIN : POWER_GOLD;
    wire [2:0] spawn_power = launch_rain || launch_bomb || special_gap != 0 || finale_due || finale_started ?
                             POWER_NONE : round_mode == CLASSIC ? POWER_SHIELD :
                             round_mode == ARCADE ? selected_power : POWER_NONE;
    wire signed [10:0] start_offset_q2 =
        -$signed({1'b0,flight_steps(spawn_profile)}) * spawn_drift;
    wire [9:0] launch_x = spawn_apex_x + 10'(start_offset_q2 >>> 2);

    fruit_spawner #(.SIM_SEED(SIM_SEED)) spawner (
        .clk(clk), .frame_tick(frame_tick), .start_round(start_round), .playing(playing),
        .paused(pause_round || frozen || rain_active), .end_round(playing && round_ends), .mode(round_mode),
        .rush(rush), .finale(finale_due), .finale_launch(finale_launch),
        .free_slots(3'd4 - count_targets(target_active)), .launch_valid(launch_valid),
        .launch_apex_x(launch_apex_x), .launch_profile(launch_profile),
        .launch_drift_q2(launch_drift_q2), .launch_kind(launch_kind), .launch_bomb(launch_bomb)
    );

    always @(posedge clk) begin
        // Audio events are one clock wide, even on adjacent video frames.
        sound <= 0;
        rush_tick <= 0;
        if (saved_best_valid) begin
            if (saved_best[11:0] > best_classic) best_classic <= saved_best[11:0];
            if (saved_best[23:12] > best_arcade) best_arcade <= saved_best[23:12];
            if (saved_best[35:24] > best_zen) best_zen <= saved_best[35:24];
        end
        if (frame_tick) begin
            previous_button <= start_button;
            if (!pause_round) begin
                if (bomb_flash != 0) bomb_flash <= bomb_flash - 1'b1;
                if (bonus_frames != 0) bonus_frames <= bonus_frames - 1'b1;
                if (record_frames != 0) record_frames <= record_frames - 1'b1;
                if (intro_frames != 0) intro_frames <= intro_frames - 1'b1;
                if (score_flash != 0) score_flash <= score_flash - 1'b1;
                if (penalty_frames != 0) penalty_frames <= penalty_frames - 1'b1;
                // Keep effects for up to two batches while their popups fade.
                for (integer effect = 0; effect < 8; effect = effect + 1)
                    if (cut_frames[5*effect +: 5] != 0)
                        cut_frames[5*effect +: 5] <= cut_frames[5*effect +: 5] - 1'b1;
            end
            pending_sample <= 0;
            pending_loss <= 0;
            if (trail_energy != 0) trail_energy <= trail_energy - 1'b1;
            if (pause_round || pending_loss || idle_frames >= 6) begin
                trail_valid <= 0;
                trail_energy <= 0;
            end else if (pending_sample && pending_present && cursor_visible && speed >= 13'd3) begin
                trail_x <= {trail_x[29:0],cursor_x};
                trail_y <= {trail_y[26:0],cursor_y};
                trail_valid <= trail_energy == 0 ? 4'b0001 : {trail_valid[2:0],1'b1};
                trail_energy <= speed >= 45 ? 4'd15 : 4'd10;
            end
            if (pending_sample) begin
                cursor_visible <= pending_present;
                cursor_x <= pending_x;
                cursor_y <= pending_y;
                idle_frames <= 0;
            end else if (idle_frames == 5'd20) begin
                cursor_visible <= 0;
            end else idle_frames <= idle_frames + 1'b1;
            if (start_round) begin
                playing <= 1;
                game_over <= 0;
                target_active <= 0;
                target_power <= 0;
                freeze_frames <= 0;
                double_frames <= 0;
                rain_left <= 0;
                rain_delay <= 0;
                shield <= 0;
                special_gap <= selected_mode == CLASSIC ? 4'd5 : 4'd6;
                arcade_power <= 0;
                finale_started <= 0;
                total_hits <= 0;
                total_misses <= 0;
                total_bombs <= 0;
                result_combo <= 0;
                cursor_visible <= 0;
                score <= 0;
                score_value <= 0;
                round_mode <= selected_mode;
                misses_left <= 3;
                remaining_time <= selected_mode == ARCADE ? 7'd60 : selected_mode == ZEN ? 7'd90 : 7'd0;
                second_frames <= 0;
                bomb_flash <= 0;
                bonus_frames <= 0;
                intro_frames <= 20;
                score_flash <= 0;
                penalty_frames <= 0;
                new_best <= 0;
                record_frames <= 0;
                cut_frames <= 0;
                effect_head <= 0;
                stroke_active <= 0;
                stroke_fruit <= 0;
                stroke_points <= 0;
                stroke_bombs <= 0;
                trail_valid <= 0;
                trail_energy <= 0;
            end else if (playing) begin
                if (!pause_round) begin
                    if (freeze_frames != 0) freeze_frames <= freeze_frames - 1'b1;
                    if (double_frames != 0) double_frames <= double_frames - 1'b1;
                    if (rain_delay != 0 && !frozen) rain_delay <= rain_delay - 1'b1;
                    if (|ice_hits) freeze_frames <= 120;
                    if (|double_hits) double_frames <= 300;
                    if (|rain_hits && !finale_due && !finale_started) rain_left <= 10;
                    if (rush && !frozen && (second_tick || (remaining_time <= 3 && second_frames == 29)))
                        rush_tick <= 1;
                    if (finale_launch) begin
                        finale_started <= 1;
                        rain_left <= 0;
                    end
                    if (block_bomb || block_miss) shield <= 0;
                    else if (|shield_hits) shield <= 1;
                    total_hits <= add_to_count(total_hits,fruit_count);
                    total_misses <= add_to_count(total_misses,missed);
                    total_bombs <= add_to_count(total_bombs,bomb_count);
                    for (integer slot = 0; slot < 4; slot = slot + 1) begin
                        if (target_active[slot]) begin
                            if (sliced[slot] || (!frozen && expired[slot])) target_active[slot] <= 0;
                            else if (!frozen) begin
                                height[slot] <= next_height[slot];
                                position_x[slot] <= next_x[slot][9:0];
                                age[slot] <= age[slot] + 1'b1;
                            end
                        end
                    end

                    if (spawn_target) begin
                        target_active[free_slot] <= 1;
                        position_x[free_slot] <= launch_x;
                        height[free_slot] <= LAUNCH_Y;
                        apex_x[free_slot] <= spawn_apex_x;
                        age[free_slot] <= 0;
                        profile[free_slot] <= spawn_profile;
                        drift_q2[free_slot] <= spawn_drift;
                        fruit_type[2*free_slot +: 2] <= spawn_kind;
                        bomb[free_slot] <= !launch_rain && launch_bomb;
                        target_power[3*free_slot +: 3] <= spawn_power;
                        if (launch_rain) begin
                            rain_delay <= 5;
                            if (!(|rain_hits)) rain_left <= rain_left - 1'b1;
                        end else if (!launch_bomb && round_mode != ZEN) begin
                            if (special_gap != 0) special_gap <= special_gap - 1'b1;
                            else if (spawn_power != POWER_NONE) begin
                                special_gap <= 9;
                                if (round_mode == ARCADE) arcade_power <= arcade_power + 1'b1;
                            end
                        end
                    end

                    if (round_mode == CLASSIC) misses_left <= lives_after;
                    else if (!frozen) begin
                        second_frames <= second_tick ? 6'd0 : second_frames + 1'b1;
                        if (second_tick) remaining_time <= remaining_time - 1'b1;
                    end
                end
                if (close_previous || round_ends) begin
                    score_value <= score_after;
                    score <= score_digits;
                    if (score_after > score_value) score_flash <= 10;
                    if (previous_combo || final_combo) begin
                        bonus_frames <= 39;
                        combo_count <= final_combo ? current_fruit : stroke_fruit;
                        combo_path <= {final_combo && close_previous ? {cursor_x,cursor_y} : stroke_origin,
                                       final_combo && swipe ? {pending_x,pending_y} : stroke_tip};
                        if ((final_combo ? current_fruit : stroke_fruit) > result_combo)
                            result_combo <= final_combo ? current_fruit : stroke_fruit;
                    end
                    if (round_mode == ARCADE && settled_bombs != 0) begin
                        penalty_amount <= {settled_bombs,3'b0};
                        penalty_frames <= 24;
                    end
                end
                if (round_ends || (close_previous && !swipe)) begin
                    stroke_active <= 0;
                    stroke_fruit <= 0;
                    stroke_points <= 0;
                    stroke_bombs <= 0;
                end else if (swipe) begin
                    if (!stroke_active || close_previous) begin
                        stroke_age <= 1;
                        stroke_origin <= {cursor_x,cursor_y};
                    end else stroke_age <= stroke_age + 1'b1;
                    stroke_tip <= {pending_x,pending_y};
                    stroke_active <= 1;
                    stroke_idle <= 0;
                    stroke_fruit <= current_fruit;
                    stroke_points <= current_points;
                    stroke_bombs <= current_bombs;
                    stroke_dx <= dx;
                    stroke_dy <= dy;
                end else if (stroke_active) begin
                    stroke_age <= stroke_age + 1'b1;
                    stroke_idle <= stroke_idle + 1'b1;
                end

                if (|fruit_hits) begin
                    sound <= 1;
                    effect_head <= effect_head_after;
                    for (integer slot = 0; slot < 4; slot = slot + 1) begin : record_cut
                        integer destination;
                        destination = int'(effect_destinations[3*slot +: 3]);
                        if (fruit_hits[slot]) begin
                            cut_x[10*destination +: 10] <= target_x[10*slot +: 10];
                            cut_y[9*destination +: 9] <= target_y[9*slot +: 9];
                            cut_frames[5*destination +: 5] <= CUT_DURATION;
                            cut_award[5*destination +: 5] <= awards[5*slot +: 5];
                            cut_style[2*destination +: 2] <= fruit_type[2*slot +: 2];
                            cut_direction[7*destination +: 7] <= swipe_direction;
                        end
                    end
                end
                if (bomb_hit) begin
                    bomb_flash <= 9;
                    for (integer slot = 0; slot < 4; slot = slot + 1)
                        if (sliced[slot] && bomb[slot]) begin
                            bomb_x <= target_x[10*slot +: 10];
                            bomb_y <= target_y[9*slot +: 9];
                        end
                    sound <= 2;
                end
                if (round_ends) begin
                    if (score_digits > best) begin
                        new_best <= 1;
                        record_frames <= 40;
                        case (round_mode)
                            CLASSIC: best_classic <= score_digits;
                            ARCADE: best_arcade <= score_digits;
                            default: best_zen <= score_digits;
                        endcase
                    end
                    playing <= 0;
                    game_over <= 1;
                    target_active <= 0;
                    if (!bomb_hit) sound <= 3;
                end
            end
        end
        if (sample_valid) begin
            pending_sample <= 1;
            if (!sample_present) pending_loss <= 1;
            pending_present <= sample_present;
            pending_x <= sample_x;
            pending_y <= sample_y;
        end
    end
endmodule
