`timescale 1ns/1ps
module fruit_game #(
    parameter [11:0] CURSOR_DEAD_ZONE = 3,
    parameter [11:0] CURSOR_FAST_THRESHOLD = 20,
    parameter integer CURSOR_SLOW_SHIFT = 2
) (
    input wire clk, frame_tick, start_button, pause_round,
    input wire [1:0] mode_switch,
    input wire sample_valid, sample_present,
    input wire [9:0] sample_x,
    input wire [8:0] sample_y,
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
    output reg [15:0] cut_award = 0, cut_style = 0,
    output reg [7:0] cut_vertical = 0,
    output reg [11:0] score = 0,
    output wire [11:0] best,
    output reg [1:0] sound = 0
);
    localparam signed [12:0] GROUND = 13'sd1920;
    localparam signed [12:0] RIGHT_EDGE = 13'sd2560;
    localparam [4:0] CUT_DURATION = 24;
    localparam [1:0] CLASSIC = 0, ARCADE = 1, ZEN = 2;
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
    reg [3:0] stroke_age = 0, stroke_idle = 0, stroke_fruit = 0;
    reg [2:0] stroke_bombs = 0;
    reg signed [11:0] stroke_dx = 0, stroke_dy = 0;

    reg [2:0] effect_head = 0;
    reg signed [12:0] position_x [0:3];
    reg signed [5:0] vx [0:3];
    reg signed [12:0] height [0:3];
    reg signed [8:0] velocity [0:3];
    wire signed [12:0] next_height [0:3], next_x [0:3];

    reg [5:0] delay_frames = 0;
    reg [2:0] launches = 0;
    reg [2:0] wave_left = 0, wave_index = 0;
    reg [9:0] wave_origin = 0;
    reg wave_from_right = 0;
    reg signed [5:0] wave_speed = 0;
    reg wave_has_bomb = 0;
    reg [7:0] random_bits = 8'hA7;
    reg previous_button = 0;
    reg pending_sample = 0, pending_present = 0, pending_loss = 0;
    reg [9:0] pending_x = 0;
    reg [8:0] pending_y = 0;
    reg [4:0] idle_frames = 0;
    reg [9:0] raw_x = 0;
    reg [8:0] raw_y = 0;
    wire [9:0] filter_x = pending_sample && pending_present ? pending_x : raw_x;
    wire [8:0] filter_y = pending_sample && pending_present ? pending_y : raw_y;
    wire signed [11:0] filter_dx = $signed({2'b0,filter_x}) - $signed({2'b0,cursor_x});
    wire signed [11:0] filter_dy = $signed({3'b0,filter_y}) - $signed({3'b0,cursor_y});
    wire [11:0] error_x = filter_dx[11] ? -filter_dx : filter_dx;
    wire [11:0] error_y = filter_dy[11] ? -filter_dy : filter_dy;
    wire [11:0] cursor_error = error_x > error_y ? error_x : error_y;
    wire filter_update = cursor_visible && cursor_error > CURSOR_DEAD_ZONE;
    wire [3:0] filter_shift = cursor_error >= CURSOR_FAST_THRESHOLD ? 4'd0 :
                             cursor_error >= 8 ? 4'd1 : 4'(CURSOR_SLOW_SHIFT);
    function automatic signed [11:0] cursor_step(input signed [11:0] delta, input [3:0] amount);
        reg signed [11:0] magnitude;
        begin
            magnitude = (delta < 0 ? -delta : delta) >>> amount;
            cursor_step = delta < 0 ? -magnitude : magnitude;
        end
    endfunction

    wire signed [11:0] dx = $signed({2'b0,pending_x}) - $signed({2'b0,raw_x});
    wire signed [11:0] dy = $signed({3'b0,pending_y}) - $signed({3'b0,raw_y});
    wire [11:0] abs_dx = dx[11] ? -dx : dx;
    wire [11:0] abs_dy = dy[11] ? -dy : dy;
    wire [12:0] speed = {1'b0,abs_dx} + {1'b0,abs_dy};
    wire swipe = !pause_round && pending_sample && pending_present && !pending_loss &&
                 cursor_visible && idle_frames < 6 && speed >= 13'd8;
    wire [3:0] sliced, expired;

    for (genvar slot = 0; slot < 4; slot++) begin : target
        wire [9:0] x = target_x[10*slot +: 10];
        wire [8:0] y = target_y[9*slot +: 9];
        assign target_x[10*slot +: 10] = target_active[slot] ? position_x[slot][11:2] : 10'd0;
        assign next_x[slot] = position_x[slot] + {{7{vx[slot][5]}},vx[slot]};
        assign next_height[slot] = height[slot] + {{4{velocity[slot][8]}},velocity[slot]};
        assign target_y[9*slot +: 9] = !target_active[slot] || height[slot] < 0
                                      ? 9'd0 : height[slot][10:2];
        assign expired[slot] = target_active[slot] &&
                               ((velocity[slot] > 0 && next_height[slot] >= GROUND) ||
                                 next_x[slot] < 0 || next_x[slot] >= RIGHT_EDGE);

        wire [1:0] kind = fruit_type[slot*2 +: 2];
        wire signed [10:0] radius = bomb[slot] ? 11'sd22 : kind == 0 ? 11'sd14 :
                                    kind == 1 ? 11'sd22 : 11'sd30;
        wire signed [12:0] diagonal = kind == 0 ? 13'sd22 : kind == 1 ? 13'sd34 : 13'sd46;
        wire [11:0] long_axis = abs_dx >= abs_dy ? abs_dx : abs_dy;
        wire [11:0] short_axis = abs_dx >= abs_dy ? abs_dy : abs_dx;
        wire [25:0] reach = bomb[slot] ? speed * 26'd44 :
                            kind == 0 ? long_axis * 26'd28 + short_axis * 26'd16 :
                            kind == 1 ? long_axis * 26'd44 + short_axis * 26'd24 :
                                        long_axis * 26'd60 + short_axis * 26'd32;
        wire signed [10:0] left_edge = $signed({1'b0,x}) - radius;
        wire signed [10:0] right_edge = $signed({1'b0,x}) + radius;
        wire signed [10:0] top_edge = $signed({2'b0,y}) - radius;
        wire signed [10:0] bottom_edge = $signed({2'b0,y}) + radius;
        // Separating axis test for a swipe segment against this target's hit box.
        wire signed [12:0] mid_x2 = $signed({3'b0,pending_x}) + $signed({3'b0,raw_x})
                                  - $signed({2'b0,x,1'b0});
        wire signed [12:0] mid_y2 = $signed({4'b0,pending_y}) + $signed({4'b0,raw_y})
                                  - $signed({3'b0,y,1'b0});
        wire signed [24:0] cross_x = dx * mid_y2;
        wire signed [24:0] cross_y = dy * mid_x2;
        wire signed [25:0] axis_distance = {cross_x[24],cross_x} - {cross_y[24],cross_y};
        wire [25:0] abs_cross = axis_distance[25] ? -axis_distance : axis_distance;
        wire overlap = ($signed({1'b0,pending_x}) >= left_edge || $signed({1'b0,raw_x}) >= left_edge) &&
                       ($signed({1'b0,pending_x}) <= right_edge || $signed({1'b0,raw_x}) <= right_edge) &&
                       ($signed({2'b0,pending_y}) >= top_edge || $signed({2'b0,raw_y}) >= top_edge) &&
                       ($signed({2'b0,pending_y}) <= bottom_edge || $signed({2'b0,raw_y}) <= bottom_edge);
        wire signed [12:0] a_x = $signed({3'b0,raw_x}) - $signed({3'b0,x});
        wire signed [12:0] a_y = $signed({4'b0,raw_y}) - $signed({4'b0,y});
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
    wire [2:0] missed = count_targets(expired & ~bomb & ~sliced);
    wire [1:0] lives_after = missed >= {1'b0,misses_left} ? 2'd0 : misses_left - missed[1:0];
    wire [3:0] cherries;
    for (genvar slot = 0; slot < 4; slot++) begin : awards
        assign cherries[slot] = fruit_hits[slot] && fruit_type[2*slot +: 2] == 0;
    end
    wire [4:0] frame_points = {2'b0,fruit_count} + ({2'b0,count_targets(cherries)} << 1);
    reg [4:0] stroke_points = 0;
    wire second_tick = second_frames == 59;
    wire round_ends = !pause_round &&
                      (round_mode == CLASSIC ? (bomb_hit || lives_after == 0) :
                       (second_tick && remaining_time == 1));

    wire signed [23:0] direction_x = dx * stroke_dx;
    wire signed [23:0] direction_y = dy * stroke_dy;
    wire signed [24:0] direction_dot = {direction_x[23],direction_x} + {direction_y[23],direction_y};
    wire close_previous = stroke_active &&
                          (pause_round || pending_loss || stroke_age == 9 || stroke_idle == 5 ||
                           (swipe && direction_dot < 0));
    wire [3:0] current_fruit = (close_previous ? 4'd0 : stroke_fruit) + {1'b0,fruit_count};
    wire [2:0] current_bombs = (close_previous ? 3'd0 : stroke_bombs) + bomb_count;
    wire [4:0] current_points = (close_previous ? 5'd0 : stroke_points) + frame_points;
    wire previous_combo = close_previous && stroke_fruit >= 3 && stroke_bombs == 0;
    wire final_combo = round_ends && current_fruit >= 3 && current_bombs == 0;
    wire [3:0] settled_bombs = (close_previous ? {1'b0,stroke_bombs} : 4'd0) +
                               (round_ends ? {1'b0,current_bombs} : 4'd0);

    function automatic [9:0] settle_stroke(
        input [9:0] current_score,
        input [3:0] fruits,
        input [4:0] points,
        input [2:0] bombs,
        input arcade
    );
        reg signed [11:0] total;
        begin
            total = $signed({2'b0,current_score}) + $signed({7'b0,points}) +
                    ((fruits >= 3 && bombs == 0) ? 12'sd2 : 12'sd0) -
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

    wire arcade_bomb_wave = round_mode == ARCADE && launches == 2;
    wire [2:0] wave_size = random_bits[1:0] == 0 ? 3'd2 :
                           random_bits[1:0] == 3 ? 3'd4 : 3'd3;
    wire [1:0] free_slot = !target_active[0] ? 2'd0 : !target_active[1] ? 2'd1 :
                           !target_active[2] ? 2'd2 : 2'd3;
    // Common heading and speed preserve spacing as the batch drifts across.
    wire [9:0] lane_x = wave_origin + 10'(124 * wave_index) + {7'b0,random_bits[2:0]};
    wire [9:0] launch_x = wave_from_right ? 10'd639 - lane_x : lane_x;
    wire signed [8:0] launch_velocity = -9'sd64 - $signed({5'b0,random_bits[6:3]});
    wire [5:0] stagger = 6'd5 + {5'b0,random_bits[7]};
    wire [5:0] group_gap = (round_mode == ARCADE ? 6'd18 : 6'd25) + {2'b0,random_bits[3:0]};

    always @(posedge clk) begin
        // Audio events are one clock wide, even on adjacent video frames.
        sound <= 0;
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
            end else if (filter_update && (!pending_sample || pending_present)) begin
                trail_x <= {trail_x[29:0],cursor_x};
                trail_y <= {trail_y[26:0],cursor_y};
                trail_valid <= trail_energy == 0 ? 4'b0001 : {trail_valid[2:0],1'b1};
                trail_energy <= 13;
            end
            if (pending_sample) begin
                cursor_visible <= pending_present;
                raw_x <= pending_x;
                raw_y <= pending_y;
                idle_frames <= 0;
            end else if (idle_frames == 5'd20) begin
                cursor_visible <= 0;
            end else idle_frames <= idle_frames + 1'b1;
            if (pending_sample && pending_present && (!cursor_visible || pending_loss || idle_frames >= 6)) begin
                cursor_x <= pending_x;
                cursor_y <= pending_y;
            end else if (filter_update && (!pending_sample || pending_present)) begin
                cursor_x <= cursor_x + 10'(cursor_step(filter_dx,filter_shift));
                cursor_y <= cursor_y + 9'(cursor_step(filter_dy,filter_shift));
            end

            if (!playing && start_button && !previous_button) begin
                playing <= 1;
                game_over <= 0;
                target_active <= 0;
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
                launches <= 0;
                wave_left <= 0;
                wave_has_bomb <= 0;
                trail_valid <= 0;
                trail_energy <= 0;
                delay_frames <= 20;
            end else if (playing) begin
                if (!pause_round) begin
                    for (integer slot = 0; slot < 4; slot = slot + 1) begin
                        if (target_active[slot]) begin
                            if (sliced[slot] || expired[slot]) target_active[slot] <= 0;
                            else begin
                                height[slot] <= next_height[slot];
                                position_x[slot] <= next_x[slot];
                                velocity[slot] <= velocity[slot] + 9'sd3;
                            end
                        end
                    end

                    if (delay_frames != 0) delay_frames <= delay_frames - 1'b1;
                    else if (!round_ends && wave_left == 0 && target_active == 0) begin
                        wave_left <= wave_size;
                        wave_index <= 0;
                        wave_has_bomb <= arcade_bomb_wave;
                        wave_origin <= 10'd54 + {7'b0,random_bits[6:4]};
                        wave_from_right <= random_bits[7];
                        wave_speed <= 6'sd6 + {3'b0,random_bits[5:3]};
                        if (round_mode == ARCADE) launches <= arcade_bomb_wave ? 3'd0 : launches + 1'b1;
                    end else if (!round_ends && wave_left != 0 && !(&target_active)) begin
                        target_active[free_slot] <= 1;
                        position_x[free_slot] <= $signed({1'b0,launch_x,2'b0});
                        vx[free_slot] <= wave_from_right ? -wave_speed : wave_speed;
                        height[free_slot] <= GROUND - $signed({8'b0,random_bits[5:3],2'b0});
                        velocity[free_slot] <= launch_velocity;
                        fruit_type[2*free_slot +: 2] <= random_bits[3:2] == 0 ? 2'd0 :
                                                      random_bits[3:2] == 3 ? 2'd2 : 2'd1;
                        bomb[free_slot] <= (round_mode == CLASSIC && launches == 4) ||
                                           (wave_has_bomb && wave_left == 1);
                        if (round_mode == CLASSIC) launches <= launches == 4 ? 3'd0 : launches + 1'b1;
                        wave_left <= wave_left - 1'b1;
                        wave_index <= wave_index + 1'b1;
                        random_bits <= {random_bits[6:0], ^(random_bits & 8'hb8)};
                        delay_frames <= wave_left == 1 ? group_gap : stagger;
                    end

                    if (round_mode == CLASSIC) misses_left <= lives_after;
                    else begin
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
                    if (!stroke_active || close_previous) stroke_age <= 1;
                    else stroke_age <= stroke_age + 1'b1;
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
                            cut_award[2*destination +: 2] <= cherries[slot] ? 2'd3 : 2'd1;
                            cut_style[2*destination +: 2] <= fruit_type[2*slot +: 2];
                            cut_vertical[destination] <= abs_dy <= abs_dx;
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
