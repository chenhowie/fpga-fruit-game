`timescale 1ns/1ps
module game_display #(
    parameter TEXTURED_FRUIT = 0,
    parameter SPRITE_FILE = "fruit_sprites.mem",
    parameter PALETTE_FILE = "fruit_sprite_palette.mem"
) (
    input wire pixel_clk,
    input wire [2:0] rotation_frame,
    input wire [9:0] x, y,
    input wire playing, game_over, cursor_visible,
    input wire [3:0] target_active, bomb,
    input wire [39:0] target_x,
    input wire [7:0] fruit_type,
    input wire [35:0] target_y,
    input wire [9:0] cursor_x,
    input wire [8:0] cursor_y,
    input wire [39:0] trail_x,
    input wire [35:0] trail_y,
    input wire [3:0] trail_valid, trail_energy,
    input wire [1:0] mode, lives,
    input wire menu_visible, countdown_visible, paused,
    input wire [1:0] hover_card, countdown,
    input wire [6:0] hover_frames,
    input wire [6:0] remaining_time,
    input wire [3:0] combo_count,
    input wire [5:0] bonus_frames,
    input wire [4:0] intro_frames, score_flash, penalty_frames,
    input wire new_best,
    input wire [5:0] record_frames,
    input wire [9:0] bomb_x,
    input wire [8:0] bomb_y,
    input wire [6:0] penalty_amount,
    output wire [2:0] camera_tint,
    input wire [3:0] bomb_flash,
    input wire [79:0] cut_x,
    input wire [71:0] cut_y,
    input wire [39:0] cut_frames,
    input wire [39:0] cut_award,
    input wire [15:0] cut_style,
    input wire [11:0] target_power,
    input wire [7:0] freeze_frames,
    input wire [8:0] double_frames,
    input wire [3:0] rain_left,
    input wire shield, rush,
    input wire [35:0] result_counts,
    input wire [3:0] result_combo,
    input wire [37:0] combo_path,
    input wire [55:0] cut_direction,
    input wire [11:0] score, best,
    output reg [11:0] color,
    output reg overlay_pixel
);
    import fruit_rules::*;
    localparam [55:0] CLASSIC_LABEL = "CLASSIC";
    localparam [55:0] ARCADE_LABEL = "ARCADE ";
    localparam [55:0] ZEN_LABEL = "ZEN    ";

    function automatic [55:0] mode_label(input [1:0] selection);
        case (selection)
            0: mode_label = CLASSIC_LABEL;
            1: mode_label = ARCADE_LABEL;
            default: mode_label = ZEN_LABEL;
        endcase
    endfunction

    function automatic [9:0] centered_mode_left(
        input [1:0] selection,
        input [9:0] center,
        input [3:0] scale
    );
        reg [5:0] glyph_width;
        begin
            // Six-dot cells with five painted columns in the final glyph.
            case (selection)
                0: glyph_width = 41;
                1: glyph_width = 35;
                default: glyph_width = 17;
            endcase
            centered_mode_left = center - ((10'(glyph_width) * 10'(scale)) >> 1);
        end
    endfunction

    function automatic [34:0] glyph(input [7:0] ch);
        case (ch)
            "0": glyph = 35'b01110_10001_10011_10101_11001_10001_01110;
            "1": glyph = 35'b00100_01100_00100_00100_00100_00100_01110;
            "2": glyph = 35'b01110_10001_00001_00010_00100_01000_11111;
            "3": glyph = 35'b11110_00001_00001_01110_00001_00001_11110;
            "4": glyph = 35'b00010_00110_01010_10010_11111_00010_00010;
            "5": glyph = 35'b11111_10000_10000_11110_00001_00001_11110;
            "6": glyph = 35'b01110_10000_10000_11110_10001_10001_01110;
            "7": glyph = 35'b11111_00001_00010_00100_01000_01000_01000;
            "8": glyph = 35'b01110_10001_10001_01110_10001_10001_01110;
            "9": glyph = 35'b01110_10001_10001_01111_00001_00001_01110;
            "A": glyph = 35'b01110_10001_10001_11111_10001_10001_10001;
            "B": glyph = 35'b11110_10001_10001_11110_10001_10001_11110;
            "C": glyph = 35'b01111_10000_10000_10000_10000_10000_01111;
            "D": glyph = 35'b11110_10001_10001_10001_10001_10001_11110;
            "E": glyph = 35'b11111_10000_10000_11110_10000_10000_11111;
            "F": glyph = 35'b11111_10000_10000_11110_10000_10000_10000;
            "G": glyph = 35'b01111_10000_10000_10111_10001_10001_01111;
            "I": glyph = 35'b01110_00100_00100_00100_00100_00100_01110;
            "L": glyph = 35'b10000_10000_10000_10000_10000_10000_11111;
            "M": glyph = 35'b10001_11011_10101_10101_10001_10001_10001;
            "N": glyph = 35'b10001_11001_10101_10011_10001_10001_10001;
            "O": glyph = 35'b01110_10001_10001_10001_10001_10001_01110;
            "P": glyph = 35'b11110_10001_10001_11110_10000_10000_10000;
            "R": glyph = 35'b11110_10001_10001_11110_10100_10010_10001;
            "S": glyph = 35'b01111_10000_10000_01110_00001_00001_11110;
            "T": glyph = 35'b11111_00100_00100_00100_00100_00100_00100;
            "U": glyph = 35'b10001_10001_10001_10001_10001_10001_01110;
            "V": glyph = 35'b10001_10001_10001_10001_10001_01010_00100;
            "H": glyph = 35'b10001_10001_10001_11111_10001_10001_10001;
            "W": glyph = 35'b10001_10001_10001_10101_10101_10101_01010;
            "-": glyph = 35'b00000_00000_00000_11111_00000_00000_00000;
            "X": glyph = 35'b10001_10001_01010_00100_01010_10001_10001;
            "Y": glyph = 35'b10001_10001_01010_00100_00100_00100_00100;
            "K": glyph = 35'b10001_10010_10100_11000_10100_10010_10001;
            "Z": glyph = 35'b11111_00001_00010_00100_01000_10000_11111;
            "+": glyph = 35'b00000_00100_00100_11111_00100_00100_00000;
            default: glyph = 0;
        endcase
    endfunction

    function automatic text_pixel(
        input [7:0] ch, input [2:0] col, input [2:0] row
    );
        reg [34:0] dots;
        begin
            dots = glyph(ch);
            text_pixel = 0;
            if (col < 5 && row < 7) text_pixel = dots[34 - (5 * row + col)];
        end
    endfunction

    function automatic [7:0] digit(input [3:0] number);
        digit = 8'h30 + {4'b0,number};
    endfunction

    // Six-dot glyph cells. Division is by constant, selected by the caller's scale.
    function automatic label_pixel(
        input [9:0] px, py, left, top,
        input [79:0] label_text,
        input [3:0] scale
    );
        reg [9:0] local_x, local_y, col, row;
        reg [3:0] cell_index;
        reg [7:0] ch;
        begin
            local_x = px - left;
            local_y = py - top;
            label_pixel = 0;
            case (scale)
                2: begin col=local_x >> 1; row=local_y >> 1; end
                3: begin col=local_x / 10'd3; row=local_y / 10'd3; end
                4: begin col=local_x >> 2; row=local_y >> 2; end
                default: begin col=local_x / 10'd6; row=local_y / 10'd6; end
            endcase
            if (col < 60 && row < 7) begin
                cell_index = 4'(col / 10'd6);
                ch = label_text[79-8*cell_index -: 8];
                label_pixel = text_pixel(ch,3'(col % 10'd6),row[2:0]);
            end
        end
    endfunction

    function automatic [11:0] fruit_fill(input [1:0] style);
        case (style)
            0: fruit_fill = 12'hf35;
            1: fruit_fill = 12'hf83;
            default: fruit_fill = 12'h8d2;
        endcase
    endfunction

    function automatic [11:0] power_color(input [2:0] power);
        case (power)
            POWER_ICE: power_color = 12'h7ef;
            POWER_DOUBLE: power_color = 12'hd8f;
            POWER_RAIN: power_color = 12'h9f6;
            POWER_SHIELD: power_color = 12'h5ca;
            default: power_color = 12'hfd5;
        endcase
    endfunction

    // The ROM samples the next scan position so its synchronous result aligns with x/y.
    wire [9:0] next_pixel_x = x == 799 ? 10'd0 : x + 1'b1;
    wire [9:0] next_pixel_y = x == 799 ? (y == 524 ? 10'd0 : y + 1'b1) : y;
    wire [3:0] target_visible;
    wire [47:0] target_color;
    for (genvar slot = 0; slot < 4; slot++) begin : sprite
        wire [9:0] center_x = target_x[10*slot +: 10];
        wire [9:0] center_y = {1'b0,target_y[9*slot +: 9]};
        wire [9:0] dx = x >= center_x ? x - center_x : center_x - x;
        wire [9:0] dy = y >= center_y ? y - center_y : center_y - y;
        wire [10:0] diagonal = {1'b0,dx} + {1'b0,dy};
        wire [1:0] kind = fruit_type[2*slot +: 2];
        wire [9:0] radius = {4'b0,body_radius(kind,bomb[slot])};
        wire [10:0] diagonal_limit = {5'b0,body_diagonal(kind,bomb[slot])};
        wire body = dx <= radius && dy <= radius && diagonal <= diagonal_limit;
        wire stem = dx <= 3 && y < center_y && dy >= radius - 10'd2 && dy <= radius + 10'd4;
        wire bomb_mark = (dx <= 10 && dy <= 2) || (dx <= 2 && dy <= 10);
        wire [11:0] fruit_edge = kind == 0 ? 12'h814 : kind == 1 ? 12'h831 : 12'h351;
        wire [11:0] fruit_shade = kind == 0 ? 12'hc26 : kind == 1 ? 12'hc51 : 12'h6a2;
        wire [11:0] fruit_glint = kind == 0 ? 12'hfce : kind == 1 ? 12'hfec : 12'hefa;
        wire shine = x < center_x && y < center_y && dx >= 5 && dy >= 5 &&
                     dx <= 15 && dy <= 13 && diagonal >= 16 && diagonal <= 24;
        wire shade = y >= center_y && (dy >= 10 || (x >= center_x && diagonal >= 17));
        wire [2:0] power = target_power[3*slot +: 3];
        wire special = power >= POWER_ICE && power <= POWER_GOLD && !bomb[slot];
        wire ring = special && dx <= radius + 5 && dy <= radius + 5 &&
                    diagonal > diagonal_limit + 2 && diagonal <= diagonal_limit + 7;
        wire emblem = special && dx <= 8 && dy <= 8 &&
                     (power == POWER_ICE ? (dx <= 1 || dy <= 1 || dx == dy) :
                      power == POWER_DOUBLE ? (dy == 3 || (dy == 7 && dx < 5)) :
                      power == POWER_RAIN ? (dx == dy || (dx == 6 && dy < 5)) :
                      power == POWER_SHIELD ? (dx == 6 || dy == 7 || diagonal == 8) :
                                             (dx <= 1 || dy <= 1));
        wire [11:0] skin;
        wire textured_body;
        if (TEXTURED_FRUIT) begin : model
            wire [9:0] left = center_x - radius;
            wire [9:0] top = center_y - radius;
            wire [9:0] u = next_pixel_x - left;
            wire [9:0] v = next_pixel_y - top;
            wire [10:0] u_scaled = 11'(31 * u[5:0]);
            wire [10:0] v_scaled = 11'(31 * v[5:0]);
            wire [4:0] tex_x = kind < 2 ? 5'(u_scaled / 11'd44) : 5'(u_scaled / 11'd60);
            wire [4:0] tex_y = kind < 2 ? 5'(v_scaled / 11'd44) : 5'(v_scaled / 11'd60);
            wire [2:0] spin = rotation_frame + 3'(slot);
            fruit_sprite_rom #(.SPRITE_FILE(SPRITE_FILE), .PALETTE_FILE(PALETTE_FILE)) textures (
                .clk(pixel_clk), .enable(!bomb[slot] && target_active[slot] &&
                                        u <= (radius << 1) && v <= (radius << 1)),
                .kind(kind), .view(spin), .u(tex_x), .v(tex_y),
                .opaque(textured_body), .rgb(skin)
            );
        end else begin : flat
            assign textured_body = body;
            assign skin = diagonal > diagonal_limit - 11'd4 ? fruit_edge :
                          shine ? fruit_glint : shade ? fruit_shade : fruit_fill(kind);
        end
        assign target_visible[slot] = target_active[slot] && ((bomb[slot] ? body : textured_body) || stem || ring || emblem);
        assign target_color[12*slot +: 12] = emblem ? 12'hfff : ring ? power_color(power) :
            stem ? (bomb[slot] ? 12'hff3 : 12'h6e3) :
            bomb[slot] ? (bomb_mark ? 12'hfab : diagonal > 29 ? 12'ha34 : 12'h323) : skin;
    end
    wire [7:0] split_visible, popup_visible, popup_shadow, sparks, slash_flash, cut_ring;
    wire [95:0] split_color;
    for (genvar effect = 0; effect < 8; effect++) begin : cut_effect
        wire [4:0] frames_left = cut_frames[5*effect +: 5];
        wire [4:0] age = 5'd24 - frames_left;
        wire [9:0] center_x = cut_x[10*effect +: 10];
        wire [9:0] origin_y = {1'b0,cut_y[9*effect +: 9]};
        wire signed [10:0] rel_x = $signed({1'b0,x}) - $signed({1'b0,center_x});
        wire signed [10:0] rel_y = $signed({1'b0,y}) - $signed({1'b0,origin_y});
        wire [9:0] dx = rel_x[10] ? 10'(-rel_x) : rel_x[9:0];
        wire [9:0] slash_y = rel_y[10] ? 10'(-rel_y) : rel_y[9:0];
        wire [1:0] kind = cut_style[2*effect +: 2];
        wire cut_edge, pulp;
        wire [11:0] flesh;
        fruit_cut_shape #(.TUMBLE(TEXTURED_FRUIT)) fragments (
            .rel_x(rel_x), .rel_y(rel_y), .age(age), .frames_left(frames_left), .kind(kind),
            .direction(cut_direction[7*effect +: 7]), .body(split_visible[effect]),
            .cut_edge(cut_edge), .pulp(pulp), .flesh(flesh), .slash_flash(slash_flash[effect])
        );
        assign split_color[12*effect +: 12] = cut_edge ? 12'hffd :
            TEXTURED_FRUIT && pulp ? flesh : fruit_fill(kind);

        wire [9:0] burst_y = origin_y - {5'b0,age};
        wire [9:0] fall_y = origin_y + {4'b0,age,1'b0} + {5'b0,age};
        wire [9:0] rise_dist = y >= burst_y ? y - burst_y : burst_y - y;
        wire [9:0] fall_dist = y >= fall_y ? y - fall_y : fall_y - y;
        wire [9:0] spread = {4'b0,age,1'b0} + {5'b0,age} + 10'd12;
        wire [9:0] spray_dist = dx >= spread ? dx - spread : spread - dx;
        wire [9:0] inner_dist = dx >= (spread >> 1) ? dx - (spread >> 1) : (spread >> 1) - dx;
        assign sparks[effect] = frames_left > 6 &&
                                ((spray_dist <= 3 && rise_dist <= (age < 9 ? 3 : 1)) ||
                                 (inner_dist <= 2 && fall_dist <= 3));
        wire [9:0] halo_radius = 10'd8 + {4'b0,age,1'b0};
        wire [10:0] halo_distance = {1'b0,dx} + {1'b0,slash_y};
        assign cut_ring[effect] = frames_left > 15 &&
                                  halo_distance >= {1'b0,halo_radius} &&
                                  halo_distance <= {1'b0,halo_radius} + 11'd2;
        wire [9:0] popup_center = center_x < 28 ? 10'd28 :
                                  center_x > 611 ? 10'd611 : center_x;
        wire [9:0] popup_top = origin_y < 100 ? 10'd50 :
                               origin_y - 10'd48 - {5'b0,age};
        wire [4:0] award = cut_award[5*effect +: 5];
        wire [3:0] award_tens = 4'(award / 5'd10);
        wire [3:0] award_units = 4'(award % 5'd10);
        wire [79:0] popup_text = {8'h2b,award_tens == 0 ? digit(award_units) : digit(award_tens),
                                award_tens == 0 ? 8'h20 : digit(award_units),56'h20202020202020};
        wire [3:0] popup_scale = frames_left > 20 ? 4'd4 : 4'd3;
        assign popup_visible[effect] = frames_left != 0 &&
            label_pixel(x,y,popup_center - 10'd24,popup_top,popup_text,popup_scale);
        assign popup_shadow[effect] = frames_left != 0 &&
            label_pixel(x,y,popup_center - 10'd22,popup_top + 10'd2,popup_text,popup_scale);
    end

    wire [9:0] bomb_dx = x >= bomb_x ? x - bomb_x : bomb_x - x;
    wire [9:0] bomb_dy = y >= {1'b0,bomb_y} ? y - {1'b0,bomb_y} : {1'b0,bomb_y} - y;
    wire [10:0] bomb_dist = {1'b0,bomb_dx} + {1'b0,bomb_dy};
    wire [10:0] bomb_radius = (11'd9 - {7'b0,bomb_flash}) * 11'd9 + 11'd9;
    wire bomb_ring = bomb_flash != 0 && bomb_dist >= bomb_radius && bomb_dist <= bomb_radius + 11'd5;
    wire bomb_debris = bomb_flash != 0 && bomb_dx[3:0] <= 2 && bomb_dy[3:0] <= 3 &&
                       bomb_dist > bomb_radius && bomb_dist < bomb_radius + 11'd28;
    wire flash_border = bomb_flash != 0 && (x < 10 || x >= 630 || y >= 467);
    wire [9:0] center_dx = x >= 320 ? x - 10'd320 : 10'd320 - x;
    wire [9:0] center_dy = y >= 112 ? y - 10'd112 : 10'd112 - y;
    wire [10:0] wave_radius = (11'd39 - {5'b0,bonus_frames}) * 11'd64;
    wire [10:0] wave_dist = {1'b0,center_dx} + {1'b0,center_dy};
    assign camera_tint = bomb_flash != 0 ? (bomb_flash >= 6 ? 3'b101 : 3'b100) :
                         bonus_frames >= 31 && (wave_dist <= wave_radius + 11'd44) ?
                         (wave_dist >= wave_radius ? 3'b011 : 3'b010) : 3'b000;

    wire [9:0] cursor_dx = x >= cursor_x ? x - cursor_x : cursor_x - x;
    wire [9:0] cursor_dy = y >= {1'b0,cursor_y} ? y - {1'b0,cursor_y} : {1'b0,cursor_y} - y;
    wire [10:0] cursor_dist = {1'b0,cursor_dx} + {1'b0,cursor_dy};
    wire cursor_core = cursor_dx <= 3 && cursor_dy <= 3 && cursor_dist <= 4;
    wire cursor_dot = cursor_dx <= 6 && cursor_dy <= 6 && cursor_dist <= 8;
    wire cursor_glow = cursor_dx <= 12 && cursor_dy <= 12 && cursor_dist <= 16;

    wire [49:0] nodes_x = {trail_x,cursor_x};
    wire [44:0] nodes_y = {trail_y,cursor_y};
    wire [3:0] trail_pixel, trail_core;
    for (genvar segment = 0; segment < 4; segment++) begin : blade
        wire signed [11:0] ax = $signed({2'b0,nodes_x[10*segment +: 10]});
        wire signed [11:0] ay = $signed({3'b0,nodes_y[9*segment +: 9]});
        wire signed [11:0] bx = $signed({2'b0,nodes_x[10*(segment+1) +: 10]});
        wire signed [11:0] by = $signed({3'b0,nodes_y[9*(segment+1) +: 9]});
        wire signed [11:0] px = $signed({2'b0,x});
        wire signed [11:0] py = $signed({2'b0,y});
        wire signed [11:0] dx = bx - ax, dy = by - ay;
        wire signed [11:0] offset_x = px - ax, offset_y = py - ay;
        wire signed [24:0] area = dx * offset_y - dy * offset_x;
        wire [24:0] abs_area = area[24] ? -area : area;
        wire [11:0] width_x = dx[11] ? -dx : dx;
        wire [11:0] width_y = dy[11] ? -dy : dy;
        wire [12:0] segment_speed = {1'b0,width_x} + {1'b0,width_y};
        wire signed [11:0] width = 12'(4 - segment) + (segment_speed >= 80 ? 12'd5 :
                                      segment_speed > 45 ? 12'd2 : -12'sd1);
        wire in_bounds = px >= (ax < bx ? ax : bx) - width &&
                         px <= (ax > bx ? ax : bx) + width &&
                         py >= (ay < by ? ay : by) - width &&
                         py <= (ay > by ? ay : by) + width;
        assign trail_pixel[segment] = cursor_visible && trail_valid[segment] &&
                                      trail_energy > 4'(2*segment) && in_bounds &&
                                      abs_area <= (25'(width_x) + 25'(width_y)) * 25'(width);
        assign trail_core[segment] = trail_pixel[segment] &&
                                     abs_area <= (25'(width_x) + 25'(width_y));
    end

    wire [79:0] score_text = {digit(score[11:8]),digit(score[7:4]),digit(score[3:0]),56'h20202020202020};
    wire [79:0] best_text = {digit(best[11:8]),digit(best[7:4]),digit(best[3:0]),56'h20202020202020};
    wire [6:0] time_tens = remaining_time / 7'd10;
    wire [6:0] time_units = remaining_time % 7'd10;
    wire [79:0] time_text = {digit(time_tens[3:0]),digit(time_units[3:0]),64'h2020202020202020};
    wire [79:0] current_label = {mode_label(mode),24'h202020};
    wire [9:0] title_left = centered_mode_left(mode,10'd320,4'd6);
    wire [9:0] hud_mode_left = centered_mode_left(mode,10'd524,4'd2);
    wire [79:0] combo_text = {digit(combo_count >= 10 ? combo_count - 4'd10 : combo_count),"HIT COMBO"};
    wire [79:0] combo_decade = {"1",72'h202020202020202020};
    wire [6:0] penalty_tens = penalty_amount / 7'd10;
    wire [6:0] penalty_units = penalty_amount % 7'd10;
    wire [79:0] penalty_text = {8'h2d, (penalty_tens == 0 ? digit(penalty_units[3:0]) : digit(penalty_tens[3:0])),
                                 (penalty_tens == 0 ? 8'h20 : digit(penalty_units[3:0])),56'h20202020202020};
    wire [9:0] combo_top = bonus_frames > 34 ? 10'd104 - {4'b0,bonus_frames} : 10'd66;
    wire [9:0] life_x = x - 10'd487;
    wire [4:0] heart_x = 5'(life_x % 10'd24);
    wire [4:0] heart_y = 5'(y - 10'd28);
    wire [4:0] heart_dx = heart_x >= 11 ? heart_x - 5'd11 : 5'd11 - heart_x;
    wire heart_body = heart_y < 5 ? heart_dx >= 2 && heart_dx <= 8 :
                      heart_y < 15 && heart_dx < 5'd15 - heart_y;
    wire [9:0] digit_top = score_flash > 6 ? 10'd22 : 10'd25;

    function automatic [9:0] border_position(input [9:0] u,v,w,h);
        // Start at the top center and walk top-right, right, bottom, left, top-left.
        reg [9:0] half_w;
        begin
            half_w = w >> 1;
            if (v < 4)
                border_position = u >= half_w ? u - half_w : half_w + w + (h << 1) + u;
            else if (u >= w - 10'd4) border_position = half_w + v;
            else if (v >= h - 10'd4) border_position = half_w + h + w - 1'b1 - u;
            else if (u < 4) border_position = half_w + w + (h << 1) - 1'b1 - v;
            else border_position = 10'd1023;
        end
    endfunction

    wire [1:0] screen_card, result_card;
    hand_menu_region card_pixels (.x(x), .y(y), .card(screen_card));
    hand_result_region result_pixels (.x(x), .y(y), .card(result_card));
    wire [9:0] hover_center = 10'd120 + 10'(200 * hover_card);
    wire [9:0] growth = hover_frames >= 12 ? 10'd12 : {3'b0,hover_frames};
    wire [9:0] zoom_half = 10'd88 + growth;
    wire [9:0] zoom_top = 10'd198 - growth;
    wire [9:0] zoom_height = 10'd100 + (growth << 1);
    wire zoom = hover_card != 3 && x >= hover_center - zoom_half && x < hover_center + zoom_half &&
                y >= zoom_top && y < zoom_top + zoom_height;
    wire [1:0] painted_card = zoom ? hover_card : screen_card;
    wire [9:0] card_center = 10'd120 + 10'(200 * painted_card);
    wire [9:0] card_edge = zoom ? border_position(x - card_center + zoom_half,y - zoom_top,zoom_half << 1,zoom_height) :
                                 border_position(x - card_center + 10'd88,y - 10'd198,10'd176,10'd100);
    wire [79:0] card_label = {mode_label(painted_card),24'h202020};
    wire [9:0] card_fill = hover_frames >= 119 ? 10'd648 : 10'(({5'b0,hover_frames} * 12'd27) / 12'd5);
    wire [9:0] result_fill = hover_frames >= 119 ? 10'd444 : 10'(({6'b0,hover_frames} * 13'd37) / 13'd10);
    wire [9:0] result_edge = border_position(x - (result_card == 0 ? 10'd144 : 10'd330),
                                             y - 10'd354,10'd166,10'd56);
    wire [79:0] countdown_text = {digit({2'b0,countdown}),72'h202020202020202020};
    wire results_visible = !menu_visible && !countdown_visible && !playing && game_over;

    wire signed [11:0] combo_ax = $signed({2'b0,combo_path[37:28]});
    wire signed [11:0] combo_ay = $signed({3'b0,combo_path[27:19]});
    wire signed [11:0] combo_bx = $signed({2'b0,combo_path[18:9]});
    wire signed [11:0] combo_by = $signed({3'b0,combo_path[8:0]});
    wire signed [11:0] combo_px = $signed({2'b0,x});
    wire signed [11:0] combo_py = $signed({2'b0,y});
    wire signed [11:0] combo_dx = combo_bx - combo_ax, combo_dy = combo_by - combo_ay;
    wire signed [24:0] combo_cross = combo_dx * (combo_py - combo_ay) - combo_dy * (combo_px - combo_ax);
    wire [24:0] combo_distance = combo_cross[24] ? -combo_cross : combo_cross;
    wire [11:0] combo_width_x = combo_dx[11] ? -combo_dx : combo_dx;
    wire [11:0] combo_width_y = combo_dy[11] ? -combo_dy : combo_dy;
    wire combo_trail = playing && bonus_frames >= 35 &&
        combo_px >= (combo_ax < combo_bx ? combo_ax : combo_bx) - 2 &&
        combo_px <= (combo_ax > combo_bx ? combo_ax : combo_bx) + 2 &&
        combo_py >= (combo_ay < combo_by ? combo_ay : combo_by) - 2 &&
        combo_py <= (combo_ay > combo_by ? combo_ay : combo_by) + 2 &&
        combo_distance <= (25'(combo_width_x) + 25'(combo_width_y)) << 1;

    wire [3:0] power_seconds = double_frames != 0 ? 4'((double_frames + 9'd59) / 9'd60) :
                               4'(({1'b0,freeze_frames} + 9'd59) / 9'd60);
    wire show_power = freeze_frames != 0 || double_frames != 0 || rain_left != 0 || shield || rush;
    wire [79:0] power_text = freeze_frames != 0 ? {"FREEZE ",digit(power_seconds),"  "} :
                            double_frames != 0 ? {"X2 ",digit(power_seconds),"      "} :
                            rain_left != 0 ? "FRUIT RAIN" : shield ? "SHIELD    " : "FINAL RUSH";
    wire [11:0] power_ink = power_color(freeze_frames != 0 ? POWER_ICE : double_frames != 0 ? POWER_DOUBLE :
                                       rain_left != 0 ? POWER_RAIN : shield ? POWER_SHIELD : POWER_GOLD);

    function automatic [79:0] bcd_text(input [11:0] number);
        bcd_text = {digit(number[11:8]),digit(number[7:4]),digit(number[3:0]),56'h20202020202020};
    endfunction

    always @* begin
        overlay_pixel = 0;
        color = 12'h000;
        for (integer slot = 0; slot < 4; slot = slot + 1)
            if (playing && target_visible[slot]) begin
                overlay_pixel = 1;
                color = target_color[12*slot +: 12];
            end

        for (integer effect = 0; effect < 8; effect = effect + 1) begin
            if (split_visible[effect]) begin
                overlay_pixel = 1;
                color = split_color[12*effect +: 12];
            end
            if (sparks[effect] || slash_flash[effect] || cut_ring[effect]) begin
                overlay_pixel = 1;
                color = slash_flash[effect] || cut_ring[effect] ? 12'hffd : fruit_fill(cut_style[2*effect +: 2]);
            end
        end
        if (bomb_ring || bomb_debris || flash_border) begin
            overlay_pixel = 1;
            color = bomb_ring ? 12'hfb4 : bomb_debris ? 12'hf72 : 12'hc12;
        end
        // Render every floating score after its decorative particles.
        if (|popup_shadow || |popup_visible) begin
            overlay_pixel = 1;
            color = |popup_visible ? 12'hffd : 12'h203;
        end

        if (penalty_frames != 0 && label_pixel(x,y,10'd284,10'd126,penalty_text,4'd4)) begin
            overlay_pixel = 1;
            color = 12'hf56;
        end

        if (intro_frames != 0 && playing && y >= 178 && y < 249) begin
            overlay_pixel = 1;
            color = (x[5:0] + y[5:0] + {intro_frames[3:0],2'b0}) < 12 ? 12'h174 : 12'h123;
            if (label_pixel(x,y,title_left,10'd191,current_label,4'd6)) color = 12'hbef;
        end
        if (results_visible && x >= 124 && x < 516 && y >= 112 && y < 426) begin
            overlay_pixel = 1;
            color = (x < 129 || x >= 511 || y < 117 || y >= 421) ? 12'h49b : 12'h123;
            if (label_pixel(x,y,10'd174,10'd128,"GAME OVER ",4'd4)) color = 12'hcff;
            if (label_pixel(x,y,10'd171,10'd191,"SCORE     ",4'd2) ||
                label_pixel(x,y,10'd370,10'd191,"BEST      ",4'd2)) color = 12'h8ab;
            if (label_pixel(x,y,10'd160,10'd215,score_text,4'd6) ||
                label_pixel(x,y,10'd359,10'd215,best_text,4'd6)) color = 12'hfff;
            if (new_best && (label_pixel(x,y,10'd248,10'd272,"NEW BEST  ",4'd3) ||
                (record_frames != 0 && (({1'b0,x[3:0]} + {1'b0,y[3:0]} + {2'b0,record_frames[2:0]}) < 5) &&
                 y < 309 && (x < 159 || x > 480))))
                color = 12'hfd3;
            if (label_pixel(x,y,10'd148,10'd299,"HITS      ",4'd2) ||
                label_pixel(x,y,10'd244,10'd299,"MISS      ",4'd2) ||
                label_pixel(x,y,10'd340,10'd299,"BOMB      ",4'd2) ||
                label_pixel(x,y,10'd436,10'd299,"MAX HIT   ",4'd2)) color = 12'h9df;
            if (label_pixel(x,y,10'd148,10'd320,bcd_text(result_counts[11:0]),4'd2) ||
                label_pixel(x,y,10'd244,10'd320,bcd_text(result_counts[23:12]),4'd2) ||
                label_pixel(x,y,10'd340,10'd320,bcd_text(result_counts[35:24]),4'd2) ||
                label_pixel(x,y,10'd436,10'd320,{digit(result_combo >= 10 ? 4'd1 : 4'd0),
                    digit(result_combo >= 10 ? result_combo - 4'd10 : result_combo),64'h2020202020202020},4'd2))
                color = 12'hfff;
            if (result_card != 3) begin
                color = hover_card == result_card ? 12'h286 : 12'h246;
                if (result_edge != 1023) color = hover_card == result_card && result_edge < result_fill ? 12'h9f6 : 12'h49b;
                if ((result_card == 0 && label_pixel(x,y,10'd174,10'd372,"REPLAY    ",4'd3)) ||
                    (result_card == 1 && label_pixel(x,y,10'd378,10'd372,"MENU      ",4'd3)))
                    color = 12'hfff;
            end
        end

        if (bonus_frames != 0 && playing && y >= combo_top && y < combo_top + 68) begin
            if (x >= 111 + ((y - combo_top) >> 2) && x < 517 + ((y - combo_top) >> 2)) begin
                overlay_pixel = 1;
                color = y < combo_top + 3 ? 12'hfb4 : 12'h425;
            end
            if (label_pixel(x,y,10'd153,combo_top + 10'd4,combo_text,4'd6) ||
                label_pixel(x,y,10'd300,combo_top + 10'd49,combo_count >= 4 ? "+4        " : "+2        ",4'd2) ||
                (combo_count >= 10 && label_pixel(x,y,10'd119,combo_top + 10'd4,combo_decade,4'd6))) begin
                overlay_pixel = 1;
                color = 12'hffd;
            end
        end

        if (!menu_visible && !countdown_visible && y < 55) begin
            overlay_pixel = 1;
            color = x < 209 ? 12'h123 : x < 407 ? 12'h214 : 12'h134;
            if (y < 3 || y >= 52) color = x < 209 ? 12'h4af : x < 407 ? 12'hb5e : 12'h5d9;
            if (label_pixel(x,y,10'd16,10'd7,"SCORE     ",4'd2) ||
                label_pixel(x,y,10'd232,10'd7,"BEST      ",4'd2) ||
                label_pixel(x,y,hud_mode_left,10'd7,current_label,4'd2)) color = 12'hbdf;
            if (label_pixel(x,y,10'd16,digit_top,score_text,score_flash > 6 ? 4'd4 : 4'd3))
                color = score_flash != 0 ? 12'hff5 : 12'hfff;
            if (label_pixel(x,y,10'd232,10'd25,best_text,4'd3)) color = new_best ? 12'hff2 : 12'hfbd;
            if (mode == 0 && x >= 487 && x < 559 && y >= 28 && y < 43) begin
                if (heart_body)
                    color = life_x / 10'd24 < {8'b0,lives} ? 12'hf58 : 12'h435;
            end else if (mode != 0 && (label_pixel(x,y,10'd487,10'd28,"TIME      ",4'd2) ||
                                      label_pixel(x,y,10'd555,10'd23,time_text,4'd4)))
                color = remaining_time <= 10 ? 12'hfb2 : 12'hbff;
            if (playing && mode != 0 && remaining_time <= 3 && (y < 3 || y >= 52))
                color = 12'hf22;
        end
        if (menu_visible) begin
            if (painted_card != 3) begin
                overlay_pixel = 1;
                color = zoom ? 12'h386 : 12'h135;
                if (card_edge != 1023) color = zoom && card_edge < card_fill ? 12'h9f6 :
                                                    zoom ? 12'h596 : 12'h58a;
                if (label_pixel(x,y,centered_mode_left(painted_card,card_center,4'd4),
                                10'd226,card_label,4'd4))
                    color = zoom ? 12'hfff : 12'hbdf;
            end
            if (label_pixel(x,y,10'd213,10'd125,"PICK MODE ",4'd4) ||
                label_pixel(x,y,10'd231,10'd329,"HOLD HAND ",4'd3)) begin
                overlay_pixel = 1;
                color = 12'hfff;
            end
        end
        if ((countdown_visible || paused) && x >= 148 && x < 492 && y >= 140 && y < 338) begin
            overlay_pixel = 1;
            color = x < 152 || x >= 488 || y < 144 || y >= 334 ? 12'h49b : 12'h123;
            if (paused) begin
                if (label_pixel(x,y,10'd215,10'd188,"PAUSED    ",4'd6) ||
                    label_pixel(x,y,10'd213,10'd252,"SHOW HAND ",4'd4))
                    color = 12'hbef;
            end else if (label_pixel(x,y,title_left,10'd163,current_label,4'd6) ||
                         label_pixel(x,y,10'd305,10'd238,countdown_text,4'd6))
                color = 12'hbfd;
        end
        if (playing && !paused && show_power && x >= 470 && x < 620 && y >= 57 && y < 80) begin
            overlay_pixel = 1;
            color = y < 59 ? power_ink : 12'h124;
            if (label_pixel(x,y,10'd480,10'd63,power_text,4'd2)) color = power_ink;
        end
        if (playing && freeze_frames != 0 && !paused &&
            (x < 3 || x >= 637 || y == 55 || y >= 477)) begin
            overlay_pixel = 1;
            color = 12'h7ef;
        end
        if (combo_trail && !paused) begin
            overlay_pixel = 1;
            color = 12'hffb;
        end
        if (|trail_pixel) begin
            overlay_pixel = 1;
            if (trail_pixel[0]) color = trail_energy > 7 ? (trail_core[0] ? 12'hfff : 12'h5cf) : 12'h69d;
            else if (trail_pixel[1]) color = 12'h5ce;
            else if (trail_pixel[2]) color = 12'h387;
            else color = 12'h245;
        end
        if (cursor_visible && cursor_glow) begin
            overlay_pixel = 1;
            color = cursor_core ? 12'hfff : cursor_dot ? 12'h6ff : 12'h159;
        end
    end
endmodule

module fruit_cut_shape #(parameter TUMBLE = 0) (
    input wire signed [10:0] rel_x, rel_y,
    input wire [4:0] age, frames_left,
    input wire [1:0] kind,
    input wire [6:0] direction,
    output wire body, cut_edge, pulp, slash_flash,
    output wire [11:0] flesh
);
    import fruit_rules::*;
    wire major_y = direction[6];
    wire negative_slope = direction[5];
    wire [4:0] slope = direction[4:0];
    wire signed [10:0] origin_major = major_y ? rel_y : rel_x;
    wire signed [10:0] origin_minor = major_y ? rel_x : rel_y;
    wire signed [16:0] slope_term = $signed({1'b0,slope}) * origin_major;
    wire signed [16:0] signed_slope_term = negative_slope ? -slope_term : slope_term;
    // Signed minor-axis distance in Q4 from the line minor = slope * major.
    wire signed [16:0] flash_plane = ($signed({{6{origin_minor[10]}},origin_minor}) <<< 4)
                                    - signed_slope_term;
    wire [16:0] flash_distance = flash_plane[16] ? -flash_plane : flash_plane;
    wire [10:0] flash_along = origin_major[10] ? -origin_major : origin_major;
    assign slash_flash = frames_left >= 22 && flash_distance <= 17'd16 &&
                         flash_along <= 11'd24 + {5'b0,age,1'b0};

    wire [9:0] drift_q4 = age * slope;
    wire [5:0] drift = 6'((drift_q4 + 10'd8) >> 4);
    wire signed [11:0] fall = $signed({6'b0,age,1'b0});
    wire signed [11:0] major = $signed({origin_major[10],origin_major}) - (major_y ? fall : 12'sd0);
    wire signed [11:0] minor = $signed({origin_minor[10],origin_minor}) - (major_y ? 12'sd0 : fall);
    wire signed [16:0] tilted_fall = $signed({6'b0,drift_q4,1'b0});
    wire signed [16:0] plane = flash_plane + (major_y ? (negative_slope ? -tilted_fall : tilted_fall) :
                                                      -$signed({7'b0,age,5'b0}));
    wire [16:0] distance = plane[16] ? -plane : plane;
    wire [10:0] side_offset = {2'b0,age,4'b0} + slope * drift;

    // Sample the original octagon after undoing each half's outward movement.
    // The major and minor offsets point along the cut's normal.
    wire signed [11:0] major_offset = $signed({6'b0,drift});
    wire signed [11:0] minor_offset = $signed({7'b0,age});
    wire signed [11:0] piece_major = major + ((plane[16] ^ negative_slope) ? -major_offset : major_offset);
    wire signed [11:0] half_minor = minor + (plane[16] ? minor_offset : -minor_offset);
    wire [3:0] tumble_phase = age[3:0] + (plane[16] ? 4'd4 : 4'd0);
    wire signed [11:0] shear = half_minor >>> 2;
    wire signed [11:0] half_major = TUMBLE && age > 2 ?
         piece_major + ((tumble_phase[3] ^ plane[16]) ? shear : -shear) : piece_major;
    wire [11:0] major_dist = half_major[11] ? -half_major : half_major;
    wire [11:0] minor_dist = half_minor[11] ? -half_minor : half_minor;
    wire [12:0] rolled_minor = {1'b0,minor_dist} +
                                ((TUMBLE && tumble_phase[2]) ? {3'b0,minor_dist[11:2]} : 13'd0);
    wire [12:0] diagonal_dist = {1'b0,major_dist} + rolled_minor;
    wire [11:0] radius = {6'b0,body_radius(kind,1'b0)};
    wire [12:0] diagonal_limit = {7'b0,body_diagonal(kind,1'b0)};
    assign body = frames_left > 6 && distance > {6'b0,side_offset} &&
                  major_dist <= radius && rolled_minor <= {1'b0,radius} && diagonal_dist <= diagonal_limit;
    assign cut_edge = distance <= {6'b0,side_offset} + 17'd32;
    // The face opens and narrows as each piece tumbles. Rotate its details in opposite directions.
    wire [3:0] turn = plane[16] ? half_major[3:0] - age[3:0] : half_major[3:0] + age[3:0];
    wire [2:0] opening = tumble_phase[3] ? ~tumble_phase[2:0] : tumble_phase[2:0];
    wire [16:0] face_depth = 17'd62 + {9'b0,opening,5'b0};
    assign pulp = distance <= {6'b0,side_offset} + face_depth;
    wire seed = (turn == 3 || turn == 11) && (minor_dist[2:0] == 3 || minor_dist[2:0] == 4);
    wire segment = turn[2:0] == 0 || (major_dist < 3 && minor_dist[1:0] == 1);
    wire inside_rind = diagonal_dist + 13'd4 >= diagonal_limit || major_dist + 12'd3 >= radius;
    assign flesh = kind == 2 ? (inside_rind ? 12'hae5 : seed ? 12'h523 : 12'hf67) :
                   kind == 1 ? (inside_rind || segment ? 12'hfe7 : 12'hfa2) :
                               (inside_rind ? 12'hb26 : major_dist < 4 ? 12'hfc8 : 12'hf79);
endmodule

module fruit_sprite_rom #(
    parameter SPRITE_FILE = "fruit_sprites.mem",
    parameter PALETTE_FILE = "fruit_sprite_palette.mem"
) (
    input wire clk, enable,
    input wire [1:0] kind,
    input wire [2:0] view,
    input wire [4:0] u, v,
    output wire opaque,
    output wire [11:0] rgb
);
    (* ram_style = "block" *) reg [4:0] sprites [0:24575];
    reg [11:0] colors [0:95];
    reg [4:0] texel = 0;
    reg [1:0] color_kind = 0;
    initial begin
        $readmemh(SPRITE_FILE,sprites);
        $readmemh(PALETTE_FILE,colors);
    end
    always @(posedge clk) begin
        if (enable && kind < 3) texel <= sprites[{kind,view,v,u}];
        else texel <= 0;
        color_kind <= kind < 3 ? kind : 2'd0;
    end
    assign opaque = texel != 0;
    assign rgb = colors[{color_kind,texel}];
endmodule
