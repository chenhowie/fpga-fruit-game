`timescale 1ns/1ps
module fruit_spawner #(
    parameter [31:0] SIM_SEED = 0
) (
    input wire clk, frame_tick, start_round, playing, paused, end_round,
    input wire rush, finale,
    input wire [1:0] mode,
    input wire [2:0] free_slots,
    output wire launch_valid,
    output wire [9:0] launch_apex_x,
    output wire [2:0] launch_profile,
    output wire signed [4:0] launch_drift_q2,
    output wire [1:0] launch_kind,
    output wire launch_bomb, finale_launch
);
    import fruit_rules::*;
    localparam [2:0] SOLO = 0, PAIR = 1, COMBO = 2, SCATTER = 3, DANGER = 4, NONE = 7;
    localparam [31:0] SEED_MASK = 32'h9e3779b9;

    reg [31:0] clock_count = 0, random_bits = SEED_MASK;
    reg [2:0] pattern = NONE, previous_pattern = NONE, older_pattern = NONE;
    reg [1:0] arcade_groups = 0;
    reg [3:0] classic_fruits = 0, classic_limit = 4;
    reg [5:0] wait_frames = 0, group_gap = 0;
    reg [2:0] group_size = 0;
    reg [1:0] launch_index = 0;
    reg planned = 0;
    reg planned_finale = 0, finale_finished = 0;
    // Per fruit: offset, apex X, flight profile, horizontal drift, style, bomb.
    reg [26:0] queue [0:3];

    function automatic [31:0] advance_word(input [31:0] state);
        reg [31:0] next_state;
        begin
            next_state = state;
            for (integer i = 0; i < 32; i = i + 1)
                next_state = (next_state >> 1) ^ (next_state[0] ? 32'h80200003 : 32'd0);
            advance_word = next_state;
        end
    endfunction

    // Scale an eight-bit draw into the requested range with a multiply, no divider.
    function automatic [5:0] pick(input [7:0] draw, input [5:0] choices);
        reg [13:0] scaled;
        begin
            scaled = draw * choices;
            pick = scaled[13:8];
        end
    endfunction

    function automatic [2:0] weighted_pattern(input [1:0] round_mode, input [3:0] draw);
        case (round_mode)
            CLASSIC: weighted_pattern = draw < 6 ? SOLO : draw < 11 ? PAIR : draw < 15 ? COMBO : SCATTER;
            ARCADE:  weighted_pattern = draw < 2 ? SOLO : draw < 6  ? PAIR : draw < 12 ? COMBO : SCATTER;
            default: weighted_pattern = draw < 5 ? SOLO : draw < 11 ? PAIR : draw < 15 ? COMBO : SCATTER;
        endcase
    endfunction

    function automatic [2:0] regular_profile(input [1:0] draw);
        case (draw)
            0: regular_profile = FLIGHT_22;
            1: regular_profile = FLIGHT_24;
            2: regular_profile = FLIGHT_26;
            default: regular_profile = FLIGHT_28;
        endcase
    endfunction

    function automatic [26:0] describe_fruit(
        input [2:0] kind_of_group,
        input [1:0] index,
        input [31:0] layout,
        input [7:0] draw
    );
        reg [5:0] offset;
        reg [1:0] kind, lane;
        reg [2:0] profile;
        reg signed [4:0] drift;
        reg is_bomb;
        integer apex, center, spacing;
        begin
            offset = 0;
            kind = draw[1:0] == 0 ? 2'd0 : draw[1:0] == 3 ? 2'd2 : 2'd1;
            profile = regular_profile(draw[7:6]);
            drift = 5'sd4 + 5'(2 * pick({draw[4:3],6'b0},6'd3));
            is_bomb = 0;
            case (kind_of_group)
                SOLO: apex = 144 + 16 * int'(pick(layout[15:8],6'd23));
                PAIR: begin
                    center = 240 + 16 * int'(pick(layout[15:8],6'd11));
                    apex = center + ((index[0] ^ layout[4]) ? 48 : -48);
                    if (index != 0) offset = 6'd7 + pick(layout[31:24],6'd8);
                    if (layout[7:6] == 2'd3) begin
                        // The shorter second arc reaches the shared center after a stagger.
                        apex = 320 + ((index[0] ^ layout[4]) ? -8 : 8);
                        profile = index == 0 ? FLIGHT_26 : FLIGHT_24;
                        drift = (index[0] ^ layout[4] ^ draw[5]) ? -5'sd12 : 5'sd12;
                    end
                end
                COMBO: begin
                    center = 288 + 16 * int'(pick(layout[15:8],6'd5));
                    spacing = layout[5] ? 104 : 96;
                    apex = center + (int'(index) - 1) * (layout[4] ? -spacing : spacing);
                    offset = 6'(3 * index);
                    if (layout[6]) begin
                        case (index)
                            0: profile = FLIGHT_28;
                            1: profile = FLIGHT_25;
                            default: profile = FLIGHT_22;
                        endcase
                    end else profile = FLIGHT_24 + {1'b0,layout[25:24]};
                    drift = 5'sd2 + 5'(pick({draw[4:3],6'b0},6'd3));
                end
                SCATTER: begin
                    case (layout[5:4])
                        0: lane = 2'(8'b10_00_11_01 >> (2 * index));
                        1: lane = 2'(8'b01_11_00_10 >> (2 * index));
                        2: lane = 2'(8'b11_01_10_00 >> (2 * index));
                        default: lane = 2'(8'b00_10_01_11 >> (2 * index));
                    endcase
                    center = 304 + 16 * int'(pick(layout[15:8],6'd3));
                    apex = center - 132 + 88 * int'(lane);
                    profile = regular_profile(lane + layout[7:6]);
                    case (index)
                        1: offset = 6'd6  + pick(layout[31:24],6'd5);
                        2: offset = 6'd16 + pick({layout[13:10],layout[27:24]},6'd7);
                        3: offset = 6'd28 + pick({layout[19:16],layout[31:28]},6'd9);
                        default: offset = 0;
                    endcase
                end
                default: begin
                    is_bomb = index == 1;
                    case (index)
                        0: apex = layout[7] ? (layout[5] ? 152 : 128) :
                                             144 + 24 * int'(pick(layout[15:8],6'd3));
                        1: begin
                            apex = 448 + 24 * int'(pick(layout[15:8],6'd3));
                            offset = layout[6] ? 6'd9 : 6'd6;
                            profile = draw[7] ? FLIGHT_26 : FLIGHT_24;
                        end
                        default: begin
                            apex = layout[5] ? 192 : 216;
                            offset = 14;
                        end
                    endcase
                    if (layout[4]) apex = 639 - apex;
                    drift = draw[3] ? 5'sd6 : 5'sd4;
                end
            endcase
            if (draw[5]) drift = -drift;
            describe_fruit = {offset,10'(apex),profile,drift,kind,is_bomb};
        end
    endfunction

    wire [31:0] fruit_draws = advance_word(random_bits);
    wire [31:0] next_random = advance_word(fruit_draws);
    wire [31:0] live_seed = clock_count ^ SEED_MASK;
    wire [31:0] seed = SIM_SEED != 0 ? SIM_SEED : live_seed != 0 ? live_seed : SEED_MASK;

    wire hazard_due = (mode == CLASSIC && classic_fruits >= classic_limit) ||
                      (mode == ARCADE && arcade_groups == 2);
    wire [2:0] drawn_pattern = weighted_pattern(mode,random_bits[3:0]);
    wire repeat_pattern = drawn_pattern == previous_pattern &&
                         (drawn_pattern == SCATTER || drawn_pattern == older_pattern);
    wire [2:0] candidate = finale ? COMBO : hazard_due ? DANGER :
                           repeat_pattern ? {1'b0,(drawn_pattern[1:0] + 2'd1)} : drawn_pattern;
    wire [2:0] candidate_size = candidate == DANGER ? (random_bits[7] ? 3'd3 : 3'd2) : candidate + 3'd1;
    wire [5:0] gap = mode == CLASSIC ? 6'd20 + pick(random_bits[23:16],6'd21) :
                     mode == ARCADE  ? (rush ? 6'd5 + pick(random_bits[23:16],6'd7) :
                                               6'd12 + pick(random_bits[23:16],6'd17)) :
                                        6'd24 + pick(random_bits[23:16],6'd21);

    wire [26:0] descriptor = queue[launch_index];
    wire [1:0] following_index = launch_index + 1'b1;
    wire [26:0] following = queue[following_index];
    assign {launch_apex_x,launch_profile,launch_drift_q2,launch_kind,launch_bomb} = descriptor[20:0];
    // Reserve the whole group at its first launch. Only this queue can add targets.
    wire room_to_start = pattern == DANGER ? free_slots == 4 : free_slots >= group_size;
    wire install_finale = finale && !planned_finale && launch_index == 0;
    assign launch_valid = playing && !paused && !end_round && !finale_finished &&
                          !install_finale && planned && wait_frames == 0 &&
                          (launch_index == 0 ? room_to_start : free_slots != 0);
    assign finale_launch = launch_valid && planned_finale && launch_index == 0;

    always @(posedge clk) begin
        clock_count <= clock_count + 1'b1;
        if (frame_tick) begin
            if (start_round) begin
                random_bits <= seed;
                wait_frames <= 19;
                planned <= 0;
                planned_finale <= 0;
                finale_finished <= 0;
                launch_index <= 0;
                pattern <= NONE;
                previous_pattern <= NONE;
                older_pattern <= NONE;
                arcade_groups <= 0;
                classic_fruits <= 0;
                classic_limit <= 4'd4 + 4'(pick(seed[14:7],6'd3));
            end else if (end_round) begin
                planned <= 0;
                wait_frames <= 0;
            end else if (playing && !paused) begin
                if (wait_frames != 0)
                    wait_frames <= rush && launch_index == 0 && wait_frames > 5 ? 6'd5 : wait_frames - 1'b1;
                if ((!planned || install_finale) && !finale_finished) begin
                    for (integer i = 0; i < 4; i = i + 1)
                        queue[i] <= describe_fruit(candidate,2'(i),random_bits,fruit_draws[8*i +: 8]);
                    pattern <= candidate;
                    group_size <= candidate_size;
                    group_gap <= gap;
                    random_bits <= next_random;
                    planned <= 1;
                    planned_finale <= finale;
                    launch_index <= 0;
                    if (finale) wait_frames <= 0;
                    if (mode == CLASSIC && candidate == DANGER)
                        classic_limit <= 4'd4 + 4'(pick(next_random[21:14],6'd3));
                end else if (launch_valid) begin
                    if (mode == CLASSIC)
                        classic_fruits <= launch_bomb ? 4'd0 : classic_fruits + 1'b1;
                    if ({1'b0,launch_index} + 3'd1 == group_size) begin
                        wait_frames <= group_gap - 1'b1;
                        planned <= 0;
                        launch_index <= 0;
                        if (planned_finale) finale_finished <= 1;
                        older_pattern <= previous_pattern;
                        previous_pattern <= pattern;
                        if (mode == ARCADE)
                            arcade_groups <= pattern == DANGER ? 2'd0 : arcade_groups + 1'b1;
                    end else begin
                        wait_frames <= following[26:21] - descriptor[26:21] - 1'b1;
                        launch_index <= following_index;
                    end
                end
            end
        end
    end
endmodule
