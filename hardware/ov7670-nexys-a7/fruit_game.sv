`timescale 1ns/1ps
module fruit_game (
    input wire clk, frame_tick, start_button,
    input wire [1:0] difficulty_switch,
    input wire sample_valid, sample_present,
    input wire [9:0] sample_x,
    input wire [8:0] sample_y,
    output reg playing = 0, game_over = 0,
    output reg [2:0] target_active = 0, bomb = 0,
    output wire [29:0] target_x,
    output wire [26:0] target_y,
    output reg cursor_visible = 0,
    output reg [9:0] cursor_x = 0,
    output reg [8:0] cursor_y = 0,
    output reg [1:0] combo = 0, difficulty = 0,
    output reg [5:0] remaining_time = 30,
    output reg [3:0] bomb_flash = 0,
    output wire [2:0] time_bonus,
    output reg [49:0] cut_x = 0,
    output reg [44:0] cut_y = 0,
    output reg [24:0] cut_frames = 0,
    output reg [9:0] cut_award = 0, cut_style = 0,
    output reg [11:0] score = 0, best = 0,
    output reg [1:0] sound = 0
);
    localparam signed [12:0] GROUND = 13'sd1920;
    localparam signed [12:0] RIGHT_EDGE = 13'sd2560;
    localparam [4:0] CUT_DURATION = 18;
    reg [5:0] second_frames = 0;
    reg [4:0] bonus_frames = 0;
    reg [2:0] bonus_seconds = 0;
    assign time_bonus = bonus_frames == 0 ? 3'd0 : bonus_seconds;
    reg [2:0] effect_head = 0;
    reg signed [12:0] position_x [0:2];
    reg signed [5:0] vx [0:2];
    reg signed [12:0] height [0:2];
    reg signed [8:0] velocity [0:2];
    wire signed [12:0] next_height [0:2], next_x [0:2];

    reg [5:0] delay_frames = 0;
    reg [2:0] launches = 0;
    reg [7:0] random_bits = 8'hA7;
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
    wire [25:0] reach = speed * 26'd44;
    wire swipe = pending_sample && pending_present && !pending_loss &&
                 cursor_visible && speed >= 13'd8;
    wire [2:0] sliced, expired;

    for (genvar slot = 0; slot < 3; slot++) begin : target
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

        wire signed [10:0] left_edge = $signed({1'b0,x}) - 11'sd22;
        wire signed [10:0] right_edge = $signed({1'b0,x}) + 11'sd22;
        wire signed [10:0] top_edge = $signed({2'b0,y}) - 11'sd22;
        wire signed [10:0] bottom_edge = $signed({2'b0,y}) + 11'sd22;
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
        assign sliced[slot] = target_active[slot] && swipe && overlap && abs_cross <= reach;
    end

    wire [2:0] fruit_hits = sliced & ~bomb;
    wire [2:0] bomb_hits = sliced & bomb;
    wire bomb_hit = |bomb_hits;
    wire missed_fruit = |(expired & ~bomb & ~sliced);
    wire break_combo = bomb_hit || missed_fruit;
    wire [2:0] fruit_count = {2'b0,fruit_hits[0]} + {2'b0,fruit_hits[1]} + {2'b0,fruit_hits[2]};
    wire second_tick = second_frames == 59;
    wire [2:0] gained_seconds = difficulty == 2 ? fruit_count : fruit_count << 1;
    wire [1:0] bomb_count = {1'b0,bomb_hits[0]} + {1'b0,bomb_hits[1]} + {1'b0,bomb_hits[2]};
    wire [4:0] normal_penalty = {1'b0,bomb_count,2'b0} + {3'b0,bomb_count};
    wire [4:0] bomb_penalty = difficulty == 2 ? normal_penalty << 1 : normal_penalty;
    wire signed [7:0] without_fruit = $signed({2'b0,remaining_time}) -
                                      $signed({3'b0,bomb_penalty}) - $signed({7'b0,second_tick});
    wire signed [7:0] time_sum = without_fruit + $signed({5'b0,gained_seconds});
    wire [5:0] time_after = time_sum <= 0 ? 6'd0 : time_sum >= 60 ? 6'd60 : time_sum[5:0];
    wire [5:0] effective_gain = time_after - (without_fruit < 0 ? 6'd0 : without_fruit[5:0]);

    reg [1:0] combo_after;
    reg [3:0] points;
    reg [5:0] fruit_awards;
    reg [8:0] effect_destinations;
    reg [2:0] effect_head_after;
    always @* begin
        combo_after = break_combo ? 2'd0 : combo;
        points = 0;
        fruit_awards = 0;
        effect_destinations = 0;
        effect_head_after = effect_head;
        for (integer slot = 0; slot < 3; slot = slot + 1) begin
            if (fruit_hits[slot]) begin
                if (!break_combo && combo_after != 3) combo_after = combo_after + 1'b1;
                fruit_awards[2*slot +: 2] = break_combo ? 2'd1 : combo_after;
                points = points + {2'b0,fruit_awards[2*slot +: 2]};
                effect_destinations[3*slot +: 3] = effect_head_after;
                effect_head_after = effect_head_after == 4 ? 3'd0 : effect_head_after + 1'b1;
            end
        end
    end

    wire [4:0] units = {1'b0,score[3:0]} + {1'b0,points};
    wire [4:0] tens = {1'b0,score[7:4]} + (units >= 10 ? 5'd1 : 5'd0);
    wire [4:0] hundreds = {1'b0,score[11:8]} + (tens >= 10 ? 5'd1 : 5'd0);
    wire [3:0] units_digit = units >= 10 ? units[3:0] - 4'd10 : units[3:0];
    wire [3:0] tens_digit = tens >= 10 ? tens[3:0] - 4'd10 : tens[3:0];
    wire [11:0] score_after = hundreds >= 10 ? 12'h999 : {hundreds[3:0],tens_digit,units_digit};

    wire [1:0] free_slot = !target_active[0] ? 2'd0 : !target_active[1] ? 2'd1 : 2'd2;
    wire [9:0] left_launch_x = 10'd48 + {5'b0,random_bits[5:1]};
    wire [9:0] launch_x = random_bits[0] ? 10'd639 - left_launch_x : left_launch_x;
    // 4–7 px/frame. Even at the fastest speed the apex is inside the screen.
    wire signed [5:0] launch_speed = 6'sd16 + {2'b0,random_bits[7:6],2'b0};
    wire signed [5:0] launch_vx = random_bits[0] ? -launch_speed : launch_speed;
    wire [5:0] start_seconds = difficulty_switch == 0 ? 6'd30 :
                               difficulty_switch == 1 ? 6'd25 : 6'd20;
    wire bomb_next = launches == (difficulty == 0 ? 3'd4 : difficulty == 1 ? 3'd3 : 3'd2);

    always @(posedge clk) begin
        // Audio events are one clock wide, even on adjacent video frames.
        sound <= 0;
        if (frame_tick) begin
            previous_button <= start_button;
            if (bomb_flash != 0) bomb_flash <= bomb_flash - 1'b1;
            if (bonus_frames != 0) bonus_frames <= bonus_frames - 1'b1;
            // At most three targets are already airborne, plus two launches
            // during an 18-frame effect. The five-entry ring is independent.
            for (integer effect = 0; effect < 5; effect = effect + 1)
                if (cut_frames[5*effect +: 5] != 0)
                    cut_frames[5*effect +: 5] <= cut_frames[5*effect +: 5] - 1'b1;
            pending_sample <= 0;
            pending_loss <= 0;
            if (pending_sample) begin
                cursor_visible <= pending_present;
                cursor_x <= pending_x;
                cursor_y <= pending_y;
                idle_frames <= 0;
            end else if (idle_frames == 5'd20) begin
                cursor_visible <= 0;
            end else idle_frames <= idle_frames + 1'b1;

            if (start_button && !previous_button) begin
                playing <= 1;
                game_over <= 0;
                target_active <= 0;
                cursor_visible <= 0;
                score <= 0;
                remaining_time <= start_seconds;
                second_frames <= 0;
                bomb_flash <= 0;
                bonus_frames <= 0;
                cut_frames <= 0;
                effect_head <= 0;
                combo <= 0;
                launches <= 0;
                delay_frames <= 20;
                difficulty <= difficulty_switch == 3 ? 2'd2 : difficulty_switch;
            end else if (playing) begin
                for (integer slot = 0; slot < 3; slot = slot + 1) begin
                    if (target_active[slot]) begin
                        if (sliced[slot] || expired[slot]) target_active[slot] <= 0;
                        else begin
                            height[slot] <= next_height[slot];
                            position_x[slot] <= next_x[slot];
                            velocity[slot] <= velocity[slot] + (difficulty == 0 ? 9'sd1 : 9'sd2);
                        end
                    end
                end

                if (delay_frames != 0) delay_frames <= delay_frames - 1'b1;
                else if (!(&target_active) && time_after != 0) begin
                    target_active[free_slot] <= 1;
                    position_x[free_slot] <= $signed({1'b0,launch_x,2'b0});
                    vx[free_slot] <= launch_vx;
                    height[free_slot] <= GROUND;
                    velocity[free_slot] <= difficulty == 0 ? -9'sd46 : difficulty == 1 ? -9'sd64 : -9'sd72;
                    bomb[free_slot] <= bomb_next;
                    launches <= bomb_next ? 3'd0 : launches + 1'b1;
                    random_bits <= {random_bits[6:0], ^(random_bits & 8'hb8)};
                    delay_frames <= difficulty == 0 ? 6'd31 : difficulty == 1 ? 6'd21 : 6'd13;
                end

                remaining_time <= time_after;
                second_frames <= second_tick ? 6'd0 : second_frames + 1'b1;
                combo <= combo_after;
                if (effective_gain != 0) begin
                    bonus_seconds <= effective_gain[2:0];
                    bonus_frames <= CUT_DURATION;
                end

                if (|fruit_hits) begin
                    score <= score_after;
                    if (score_after > best) best <= score_after;
                    sound <= 1;
                    effect_head <= effect_head_after;
                    for (integer slot = 0; slot < 3; slot = slot + 1) begin : record_cut
                        integer destination;
                        destination = int'(effect_destinations[3*slot +: 3]);
                        if (fruit_hits[slot]) begin
                            cut_x[10*destination +: 10] <= target_x[10*slot +: 10];
                            cut_y[9*destination +: 9] <= target_y[9*slot +: 9];
                            cut_frames[5*destination +: 5] <= CUT_DURATION;
                            cut_award[2*destination +: 2] <= fruit_awards[2*slot +: 2];
                            cut_style[2*destination +: 2] <= 2'(slot);
                        end
                    end
                end
                if (bomb_hit) begin
                    bomb_flash <= 8;
                    sound <= 2;
                end
                if (time_after == 0) begin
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
