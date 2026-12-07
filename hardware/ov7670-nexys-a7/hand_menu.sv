`timescale 1ns/1ps

module hand_menu_region (
    input wire [9:0] x, y,
    output wire [1:0] card
);
    // Code 3 represents the space outside the three cards.
    assign card = y < 198 || y >= 298 ? 2'd3 :
                  x >= 32 && x < 208 ? 2'd0 :
                  x >= 232 && x < 408 ? 2'd1 :
                  x >= 432 && x < 608 ? 2'd2 : 2'd3;
endmodule

module hand_result_region (
    input wire [9:0] x, y,
    output wire [1:0] card
);
    assign card = y < 354 || y >= 410 ? 2'd3 :
                  x >= 144 && x < 310 ? 2'd0 :
                  x >= 330 && x < 496 ? 2'd1 : 2'd3;
endmodule

module hand_menu (
    input wire clk, frame_tick,
    input wire sample_valid, sample_present,
    input wire [9:0] sample_x,
    input wire [8:0] sample_y,
    input wire game_over,
    output wire menu_visible, countdown_visible, start_round, hold_round,
    output reg paused = 0, hand_visible = 0,
    output reg [1:0] selected_mode = 0, hover_card = 3, countdown = 3,
    output reg [6:0] hover_frames = 0
);
    localparam [2:0] MENU = 0, COUNTDOWN = 1, STARTING = 2, ACTIVE = 3, RESULTS = 4;
    localparam [6:0] DWELL_FRAMES = 120;
    localparam [3:0] RETURN_FRAMES = 12;
    reg [2:0] state = MENU;
    reg [5:0] second_frames = 0;
    reg [3:0] return_frames = 0;
    reg [2:0] sample_age = 6;
    reg pending = 0, present = 0, lost = 0;
    reg [9:0] hand_x = 0;
    reg [8:0] hand_y = 0;
    // Camera samples arrive at about half the VGA tick rate. A missing hand
    // stops the round on the next tick; stale samples expire after six ticks.
    wire seen = !lost && (pending ? present : hand_visible && sample_age < 5);
    wire [1:0] mode_card, result_card;
    hand_menu_region hit_test (.x(hand_x), .y({1'b0,hand_y}), .card(mode_card));
    hand_result_region result_hit (.x(hand_x), .y({1'b0,hand_y}), .card(result_card));
    wire [9:0] growth = hover_frames >= 12 ? 10'd12 : {3'b0,hover_frames};
    wire [9:0] focus_center = 10'd120 + 10'(200 * hover_card);
    wire in_focus = hover_card != 3 && hand_x >= focus_center - 10'd88 - growth &&
                    hand_x < focus_center + 10'd88 + growth &&
                    {1'b0,hand_y} >= 10'd198 - growth && {1'b0,hand_y} < 10'd298 + growth;
    wire [1:0] card = state == RESULTS ? result_card : in_focus ? hover_card : mode_card;

    assign menu_visible = state == MENU;
    assign countdown_visible = state == COUNTDOWN || state == STARTING;
    assign start_round = state == STARTING && seen && !paused;
    assign hold_round = state == ACTIVE && (!seen || paused);

    always @(posedge clk) begin
        if (frame_tick) begin
            pending <= 0;
            lost <= 0;
            hand_visible <= seen;
            if (pending) sample_age <= 0;
            else if (sample_age < 6) sample_age <= sample_age + 1'b1;

            if (state == COUNTDOWN || state == STARTING || state == ACTIVE) begin
                if (!seen) begin
                    paused <= 1;
                    return_frames <= 0;
                end else if (paused) begin
                    if (return_frames == RETURN_FRAMES - 1'b1) begin
                        paused <= 0;
                        return_frames <= 0;
                    end else return_frames <= return_frames + 1'b1;
                end
            end
            case (state)
                MENU, RESULTS: begin
                    if (!seen || card == 3) begin
                        hover_card <= 3;
                        hover_frames <= 0;
                    end else if (card != hover_card) begin
                        hover_card <= card;
                        hover_frames <= 1;
                    end else if (hover_frames == DWELL_FRAMES - 1'b1) begin
                        hover_card <= 3;
                        hover_frames <= 0;
                        if (state == RESULTS && card == 1) state <= MENU;
                        else begin
                            if (state == MENU) selected_mode <= card;
                            countdown <= 3;
                            second_frames <= 0;
                            state <= COUNTDOWN;
                        end
                    end else hover_frames <= hover_frames + 1'b1;
                end
                COUNTDOWN: if (seen && !paused) begin
                    if (second_frames == 59) begin
                        second_frames <= 0;
                        if (countdown == 1) state <= STARTING;
                        else countdown <= countdown - 1'b1;
                    end else second_frames <= second_frames + 1'b1;
                end
                STARTING: if (start_round) state <= ACTIVE;
                ACTIVE: if (game_over) begin
                    state <= RESULTS;
                    hover_card <= 3;
                    hover_frames <= 0;
                    paused <= 0;
                end
                default: state <= MENU;
            endcase
        end
        if (sample_valid) begin
            pending <= 1;
            present <= sample_present;
            if (!sample_present) lost <= 1;
            hand_x <= sample_x;
            hand_y <= sample_y;
        end
    end
endmodule
