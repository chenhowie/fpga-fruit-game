`timescale 1ns/1ps
module fruit_game (
    input wire clk, frame_tick, start_button,
    input wire [1:0] difficulty_switch,
    input wire sample_valid, sample_present,
    input wire [9:0] sample_x,
    input wire [8:0] sample_y,
    output reg playing = 0, game_over = 0, target_active = 0, bomb = 0,
    output reg [9:0] target_x = 0,
    output wire [8:0] target_y,
    output reg cursor_visible = 0,
    output reg [9:0] cursor_x = 0,
    output reg [8:0] cursor_y = 0,
    output reg [1:0] lives = 3, combo = 0, difficulty = 0,
    output reg [11:0] score = 0, best = 0,
    output reg [1:0] sound = 0
);
    localparam signed [12:0] GROUND = 13'sd1880;
    reg signed [12:0] height = 0;
    reg signed [8:0] velocity = 0;
    wire signed [12:0] next_height = height + {{4{velocity[8]}},velocity};
    assign target_y = height < 0 ? 9'd0 : height[10:2];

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
    wire [10:0] left_edge = {1'b0,target_x} - 11'd22;
    wire [10:0] right_edge = {1'b0,target_x} + 11'd22;
    wire signed [10:0] top_edge = $signed({2'b0,target_y}) - 11'sd22;
    wire signed [10:0] bottom_edge = $signed({2'b0,target_y}) + 11'sd22;

    // Separating axis test for a swipe segment against the target's hit box.
    wire signed [12:0] mid_x2 = $signed({3'b0,pending_x}) + $signed({3'b0,cursor_x})
                              - $signed({2'b0,target_x,1'b0});
    wire signed [12:0] mid_y2 = $signed({4'b0,pending_y}) + $signed({4'b0,cursor_y})
                              - $signed({3'b0,target_y,1'b0});
    wire signed [24:0] cross_x = dx * mid_y2;
    wire signed [24:0] cross_y = dy * mid_x2;
    wire signed [25:0] axis_distance = {cross_x[24],cross_x} - {cross_y[24],cross_y};
    wire [25:0] abs_cross = axis_distance[25] ? -axis_distance : axis_distance;
    wire [12:0] speed = {1'b0,abs_dx} + {1'b0,abs_dy};
    wire [25:0] reach = speed * 26'd44;
    wire overlap = ({1'b0,pending_x} >= left_edge || {1'b0,cursor_x} >= left_edge) &&
                   ({1'b0,pending_x} <= right_edge || {1'b0,cursor_x} <= right_edge) &&
                   ($signed({2'b0,pending_y}) >= top_edge || $signed({2'b0,cursor_y}) >= top_edge) &&
                   ($signed({2'b0,pending_y}) <= bottom_edge || $signed({2'b0,cursor_y}) <= bottom_edge);
    wire hit = pending_sample && pending_present && !pending_loss && cursor_visible &&
               speed >= 13'd8 && overlap && abs_cross <= reach;
    wire [1:0] award = combo == 3 ? 2'd3 : combo + 2'd1;

    function automatic [11:0] add_point(input [11:0] value);
        begin
            if (value == 12'h999) add_point = value;
            else if (value[3:0] != 9) add_point = value + 12'h001;
            else if (value[7:4] != 9) add_point = (value & 12'hff0) + 12'h010;
            else add_point = (value & 12'hf00) + 12'h100;
        end
    endfunction
    wire [11:0] plus_one = add_point(score);
    wire [11:0] plus_two = add_point(plus_one);
    wire [11:0] next_score = award == 1 ? plus_one : award == 2 ? plus_two : add_point(plus_two);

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
                if (!target_active) begin
                    if (delay_frames != 0) delay_frames <= delay_frames - 1'b1;
                    else begin
                        target_active <= 1;
                        target_x <= 10'd96 + {2'b0,random_bits[2:0],5'b0} + {3'b0,random_bits[2:0],4'b0};
                        height <= GROUND;
                        velocity <= difficulty == 0 ? -9'sd46 : difficulty == 1 ? -9'sd64 : -9'sd72;
                        bomb <= launches == (difficulty == 0 ? 3'd4 : difficulty == 1 ? 3'd3 : 3'd2);
                        if (launches == (difficulty == 0 ? 3'd4 : difficulty == 1 ? 3'd3 : 3'd2))
                            launches <= 0;
                        else launches <= launches + 1'b1;
                        random_bits <= {random_bits[6:0], ^(random_bits & 8'hb8)};
                    end
                end else if (hit && !bomb) begin
                    target_active <= 0;
                    delay_frames <= difficulty == 0 ? 6'd24 : difficulty == 1 ? 6'd16 : 6'd8;
                    score <= next_score;
                    if (next_score > best) best <= next_score;
                    combo <= award;
                    sound <= 1;
                end else if ((hit && bomb) || (velocity > 0 && next_height >= GROUND)) begin
                    target_active <= 0;
                    delay_frames <= difficulty == 0 ? 6'd24 : difficulty == 1 ? 6'd16 : 6'd8;
                    if (hit || !bomb) begin
                        combo <= 0;
                        lives <= lives - 1'b1;
                        sound <= lives == 1 ? 2'd3 : 2'd2;
                        if (lives == 1) begin
                            playing <= 0;
                            game_over <= 1;
                        end
                    end
                end else begin
                    height <= next_height;
                    velocity <= velocity + (difficulty == 0 ? 9'sd1 : 9'sd2);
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
