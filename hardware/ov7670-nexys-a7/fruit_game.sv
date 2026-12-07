`timescale 1ns/1ps
module fruit_game (
    input wire clk, frame_tick, start_button,
    input wire [1:0] difficulty_switch,
    input wire sample_valid, sample_present,
    input wire [9:0] sample_x,
    input wire [8:0] sample_y,
    output reg playing = 0, game_over = 0,
    output reg [2:0] target_active = 0, bomb = 0,
    output reg [29:0] target_x = 0,
    output wire [26:0] target_y,
    output reg cursor_visible = 0,
    output reg [9:0] cursor_x = 0,
    output reg [8:0] cursor_y = 0,
    output reg [1:0] lives = 3, combo = 0, difficulty = 0,
    output reg [11:0] score = 0, best = 0,
    output reg [1:0] sound = 0
);
    localparam signed [12:0] GROUND = 13'sd1880;
    reg signed [12:0] height [0:2];
    reg signed [8:0] velocity [0:2];
    wire signed [12:0] next_height [0:2];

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
        assign next_height[slot] = height[slot] + {{4{velocity[slot][8]}},velocity[slot]};
        assign target_y[9*slot +: 9] = !target_active[slot] || height[slot] < 0
                                      ? 9'd0 : height[slot][10:2];
        assign expired[slot] = target_active[slot] && velocity[slot] > 0 &&
                               next_height[slot] >= GROUND;

        wire [10:0] left_edge = {1'b0,x} - 11'd22;
        wire [10:0] right_edge = {1'b0,x} + 11'd22;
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
        wire overlap = ({1'b0,pending_x} >= left_edge || {1'b0,cursor_x} >= left_edge) &&
                       ({1'b0,pending_x} <= right_edge || {1'b0,cursor_x} <= right_edge) &&
                       ($signed({2'b0,pending_y}) >= top_edge || $signed({2'b0,cursor_y}) >= top_edge) &&
                       ($signed({2'b0,pending_y}) <= bottom_edge || $signed({2'b0,cursor_y}) <= bottom_edge);
        assign sliced[slot] = target_active[slot] && swipe && overlap && abs_cross <= reach;
    end

    wire [2:0] fruit_hits = sliced & ~bomb;
    // A cut at the landing frame still counts as a hit.
    wire damaged = |((sliced & bomb) | (expired & ~bomb & ~sliced));
    reg [1:0] combo_after;
    reg [3:0] points;
    always @* begin
        combo_after = combo;
        points = 0;
        for (integer slot = 0; slot < 3; slot = slot + 1) begin
            if (fruit_hits[slot]) begin
                if (!damaged && combo_after != 3) combo_after = combo_after + 1'b1;
                points = points + (damaged ? 4'd1 : {2'b0,combo_after});
            end
        end
        // Damage takes priority over combo accumulation for the whole frame.
        if (damaged) combo_after = 0;
    end

    wire [4:0] units = {1'b0,score[3:0]} + {1'b0,points};
    wire [4:0] tens = {1'b0,score[7:4]} + (units >= 10 ? 5'd1 : 5'd0);
    wire [4:0] hundreds = {1'b0,score[11:8]} + (tens >= 10 ? 5'd1 : 5'd0);
    wire [3:0] units_digit = units >= 10 ? units[3:0] - 4'd10 : units[3:0];
    wire [3:0] tens_digit = tens >= 10 ? tens[3:0] - 4'd10 : tens[3:0];
    wire [11:0] score_after = hundreds >= 10 ? 12'h999 : {hundreds[3:0],tens_digit,units_digit};

    wire [1:0] free_slot = !target_active[0] ? 2'd0 : !target_active[1] ? 2'd1 : 2'd2;
    wire [9:0] lane_left = free_slot == 0 ? 10'd72 : free_slot == 1 ? 10'd272 : 10'd464;
    wire [9:0] lane_offset = random_bits[1:0] == 0 ? 10'd0 :
                             random_bits[1:0] == 1 ? 10'd64 : 10'd128;
    wire bomb_next = launches == (difficulty == 0 ? 3'd4 : difficulty == 1 ? 3'd3 : 3'd2);

    always @(posedge clk) begin
        if (frame_tick) begin
            previous_button <= start_button;
            sound <= 0;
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
                lives <= 3;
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
                            velocity[slot] <= velocity[slot] + (difficulty == 0 ? 9'sd1 : 9'sd2);
                        end
                    end
                end

                if (delay_frames != 0) delay_frames <= delay_frames - 1'b1;
                else if (!(&target_active) && !(damaged && lives == 1)) begin
                    target_active[free_slot] <= 1;
                    target_x[10*free_slot +: 10] <= lane_left + lane_offset;
                    height[free_slot] <= GROUND;
                    velocity[free_slot] <= difficulty == 0 ? -9'sd46 : difficulty == 1 ? -9'sd64 : -9'sd72;
                    bomb[free_slot] <= bomb_next;
                    launches <= bomb_next ? 3'd0 : launches + 1'b1;
                    random_bits <= {random_bits[6:0], ^(random_bits & 8'hb8)};
                    delay_frames <= difficulty == 0 ? 6'd31 : difficulty == 1 ? 6'd21 : 6'd13;
                end

                combo <= combo_after;
                if (|fruit_hits) begin
                    score <= score_after;
                    if (score_after > best) best <= score_after;
                    sound <= 1;
                end
                if (damaged) begin
                    lives <= lives - 1'b1;
                    sound <= lives == 1 ? 2'd3 : 2'd2;
                    if (lives == 1) begin
                        playing <= 0;
                        game_over <= 1;
                        target_active <= 0;
                    end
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
