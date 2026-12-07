`timescale 1ns/1ps
module game_display (
    input wire [9:0] x, y,
    input wire playing, game_over, cursor_visible,
    input wire [2:0] target_active, bomb,
    input wire [29:0] target_x,
    input wire [26:0] target_y,
    input wire [9:0] cursor_x,
    input wire [8:0] cursor_y,
    input wire [39:0] trail_x,
    input wire [35:0] trail_y,
    input wire [3:0] trail_valid, trail_energy,
    input wire [1:0] mode, next_mode, lives,
    input wire [6:0] remaining_time,
    input wire combo_bonus,
    input wire [3:0] bomb_flash,
    input wire [59:0] cut_x,
    input wire [53:0] cut_y,
    input wire [29:0] cut_frames,
    input wire [11:0] cut_award, cut_style,
    input wire [5:0] cut_vertical,
    input wire [11:0] score, best,
    output reg [11:0] color,
    output reg overlay_pixel
);
    localparam [87:0] SCORE_LABEL = "SCORE      ";
    localparam [87:0] BEST_LABEL  = "BEST       ";
    localparam [87:0] TIME_LABEL  = "TIME       ";
    localparam [87:0] COMBO_LABEL = "COMBO      ";
    localparam [87:0] LEFT_LABEL = "LEFT       ";
    localparam [55:0] CLASSIC_LABEL = "CLASSIC";
    localparam [55:0] ARCADE_LABEL = "ARCADE ";
    localparam [55:0] ZEN_LABEL = "ZEN    ";
    localparam [31:0] NEXT_LABEL = "NEXT";

    function automatic [55:0] mode_label(input [1:0] selection);
        case (selection)
            0: mode_label = CLASSIC_LABEL;
            1: mode_label = ARCADE_LABEL;
            default: mode_label = ZEN_LABEL;
        endcase
    endfunction
    localparam [87:0] OVER_LABEL  = " GAME OVER ";
    localparam [87:0] READY_LABEL = "SLICE FRUIT";
    localparam [87:0] START_LABEL = " PRESS BTN ";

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
            "X": glyph = 35'b10001_10001_01010_00100_01010_10001_10001;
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

    function automatic [11:0] fruit_fill(input [1:0] style);
        case (style)
            0: fruit_fill = 12'hf83;
            1: fruit_fill = 12'h8d2;
            default: fruit_fill = 12'hf4b;
        endcase
    endfunction

    wire [2:0] target_visible;
    wire [35:0] target_color;
    for (genvar slot = 0; slot < 3; slot++) begin : sprite
        wire [9:0] center_x = target_x[10*slot +: 10];
        wire [9:0] center_y = {1'b0,target_y[9*slot +: 9]};
        wire [9:0] dx = x >= center_x ? x - center_x : center_x - x;
        wire [9:0] dy = y >= center_y ? y - center_y : center_y - y;
        wire [10:0] diagonal = {1'b0,dx} + {1'b0,dy};
        wire body = dx <= 22 && dy <= 22 && diagonal <= 34;
        wire stem = dx <= 3 && y < center_y && dy >= 20 && dy <= 26;
        wire bomb_mark = (dx <= 10 && dy <= 2) || (dx <= 2 && dy <= 10);
        wire [11:0] fruit_edge = slot == 0 ? 12'h831 : slot == 1 ? 12'h351 : 12'h814;
        wire [11:0] fruit_shade = slot == 0 ? 12'hc51 : slot == 1 ? 12'h6a2 : 12'hc26;
        wire [11:0] fruit_glint = slot == 0 ? 12'hfec : slot == 1 ? 12'hefa : 12'hfce;
        wire shine = x < center_x && y < center_y && dx >= 5 && dy >= 5 &&
                     dx <= 15 && dy <= 13 && diagonal >= 16 && diagonal <= 24;
        wire shade = y >= center_y && (dy >= 10 || (x >= center_x && diagonal >= 17));
        assign target_visible[slot] = target_active[slot] && (body || stem);
        assign target_color[12*slot +: 12] = stem ? (bomb[slot] ? 12'hff3 : 12'h6e3) :
            bomb[slot] ? (bomb_mark ? 12'hfab : diagonal > 29 ? 12'ha34 : 12'h323) :
            diagonal > 30 ? fruit_edge : shine ? fruit_glint : shade ? fruit_shade : fruit_fill(2'(slot));
    end
    wire [5:0] split_visible, popup_visible, sparks, slash_flash;
    wire [71:0] split_color;
    for (genvar effect = 0; effect < 6; effect++) begin : cut_effect
        wire [4:0] frames_left = cut_frames[5*effect +: 5];
        wire [4:0] age = 5'd18 - frames_left;
        wire [9:0] center_x = cut_x[10*effect +: 10];
        wire [9:0] origin_y = {1'b0,cut_y[9*effect +: 9]};
        wire [9:0] center_y = origin_y + {4'b0,age,1'b0};
        wire [9:0] dx = x >= center_x ? x - center_x : center_x - x;
        wire [9:0] dy = y >= center_y ? y - center_y : center_y - y;
        // The two pieces separate across the cut, while both fall.
        wire [9:0] separation = cut_vertical[effect] ? dy : dx;
        wire [9:0] across = cut_vertical[effect] ? dx : dy;
        wire [9:0] half_x = separation - {5'b0,age};
        wire [10:0] diagonal = {1'b0,half_x} + {1'b0,across};
        assign split_visible[effect] = frames_left != 0 && separation > {5'b0,age} &&
                                        half_x <= 22 && across <= 22 && diagonal <= 34;
        assign split_color[12*effect +: 12] = half_x <= 2 ? 12'hffd :
                                               fruit_fill(cut_style[2*effect +: 2]);

        wire [9:0] burst_y = origin_y - {5'b0,age};
        wire [9:0] fall_y = origin_y + {4'b0,age,1'b0} + {5'b0,age};
        wire [9:0] rise_dist = y >= burst_y ? y - burst_y : burst_y - y;
        wire [9:0] fall_dist = y >= fall_y ? y - fall_y : fall_y - y;
        wire [9:0] spread = {4'b0,age,1'b0} + {5'b0,age} + 10'd12;
        wire [9:0] spray_dist = dx >= spread ? dx - spread : spread - dx;
        wire [9:0] inner_dist = dx >= (spread >> 1) ? dx - (spread >> 1) : (spread >> 1) - dx;
        assign sparks[effect] = frames_left > 2 &&
                                ((spray_dist <= 3 && rise_dist <= (age < 9 ? 3 : 1)) ||
                                 (inner_dist <= 2 && fall_dist <= 3));
        wire [9:0] slash_y = y >= origin_y ? y - origin_y : origin_y - y;
        wire [9:0] flash_length = 10'd24 + {4'b0,age,1'b0};
        assign slash_flash[effect] = frames_left >= 16 &&
                                     (cut_vertical[effect] ? slash_y <= 1 && dx <= flash_length :
                                                             dx <= 1 && slash_y <= flash_length);

        wire [9:0] popup_x = x - (center_x - 10'd8);
        wire [9:0] popup_y = y - (origin_y - 10'd34 - {5'b0,age});
        wire [7:0] popup_ch = popup_x[3] ? digit({2'b0,cut_award[2*effect +: 2]}) : "+";
        assign popup_visible[effect] = frames_left != 0 && popup_x < 16 && popup_y < 7 &&
                                        text_pixel(popup_ch,popup_x[2:0],popup_y[2:0]);
    end

    wire flash_border = bomb_flash != 0 && (x < 8 || x >= 632 || y < 5 || y >= 472);

    wire [9:0] cursor_dx = x >= cursor_x ? x - cursor_x : cursor_x - x;
    wire [9:0] cursor_dy = y >= {1'b0,cursor_y} ? y - {1'b0,cursor_y} : {1'b0,cursor_y} - y;
    wire [10:0] cursor_dist = {1'b0,cursor_dx} + {1'b0,cursor_dy};
    wire cursor_core = cursor_dx <= 3 && cursor_dy <= 3 && cursor_dist <= 4;
    wire cursor_dot = cursor_dx <= 6 && cursor_dy <= 6 && cursor_dist <= 8;
    wire cursor_glow = cursor_dx <= 8 && cursor_dy <= 8 && cursor_dist <= 11;

    wire [49:0] nodes_x = {trail_x,cursor_x};
    wire [44:0] nodes_y = {trail_y,cursor_y};
    wire [3:0] trail_pixel;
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
        localparam signed [11:0] WIDTH = 12'(4 - segment);
        wire in_bounds = px >= (ax < bx ? ax : bx) - WIDTH &&
                         px <= (ax > bx ? ax : bx) + WIDTH &&
                         py >= (ay < by ? ay : by) - WIDTH &&
                         py <= (ay > by ? ay : by) + WIDTH;
        assign trail_pixel[segment] = cursor_visible && trail_valid[segment] &&
                                      trail_energy > 4'(2*segment) && in_bounds &&
                                      abs_area <= (25'(width_x) + 25'(width_y)) * 25'(WIDTH);
    end

    // HUD cells use 2x2 pixels per glyph dot, with eight dots per cell.
    wire [5:0] hud_cell = x[9:4];
    wire [6:0] time_tens = remaining_time / 7'd10;
    wire [6:0] time_units = remaining_time % 7'd10;
    wire [55:0] current_label = mode_label(mode);
    wire [55:0] next_label = mode_label(next_mode);
    reg [7:0] hud_ch;
    reg [7:0] panel_ch;
    // The two prompt lines start at x=232 and y=184/216.
    wire [9:0] panel_x = x - 10'd232;
    wire [3:0] panel_cell = panel_x[7:4];
    always @* begin
        hud_ch = " ";
        case (hud_cell)
            1,2,3,4,5: hud_ch = SCORE_LABEL[87-8*(hud_cell-1) -: 8];
            6: hud_ch = digit(score[11:8]);
            7: hud_ch = digit(score[7:4]);
            8: hud_ch = digit(score[3:0]);
            10,11,12,13: hud_ch = BEST_LABEL[87-8*(hud_cell-10) -: 8];
            14: hud_ch = digit(best[11:8]);
            15: hud_ch = digit(best[7:4]);
            16: hud_ch = digit(best[3:0]);
            18,19,20,21: hud_ch = mode == 0 ? LEFT_LABEL[87-8*(hud_cell-18) -: 8] :
                                                             TIME_LABEL[87-8*(hud_cell-18) -: 8];
            22: hud_ch = mode == 0 ? digit({2'b0,lives}) : digit(time_tens[3:0]);
            23: if (mode != 0) hud_ch = digit(time_units[3:0]);
            25,26,27,28,29: if (combo_bonus) hud_ch = COMBO_LABEL[87-8*(hud_cell-25) -: 8];
            30: if (combo_bonus) hud_ch = "+";
            31: if (combo_bonus) hud_ch = "2";
            32,33,34,35,36,37,38: hud_ch = current_label[55-8*(hud_cell-32) -: 8];
            default: ;
        endcase

        panel_ch = " ";
        if (panel_x < 192) begin
            if (y >= 184 && y < 198)
                panel_ch = panel_cell < 11 ?
                           (game_over ? OVER_LABEL[87-8*panel_cell -: 8] : READY_LABEL[87-8*panel_cell -: 8]) : " ";
            else if (panel_cell < 11 && y >= 216 && y < 230) panel_ch = START_LABEL[87-8*panel_cell -: 8];
            else if (game_over && y >= 232 && y < 246) begin
                if (panel_cell < 4) panel_ch = NEXT_LABEL[31-8*panel_cell -: 8];
                else if (panel_cell >= 5) panel_ch = next_label[55-8*(panel_cell-5) -: 8];
            end
        end

        overlay_pixel = 0;
        color = 12'h000;

        for (integer slot = 0; slot < 3; slot = slot + 1) begin
            if (playing && target_visible[slot]) begin
                overlay_pixel = 1;
                color = target_color[12*slot +: 12];
            end
        end

        if (!playing && x >= 208 && x < 432 && y >= 160 && y < 254) begin
            overlay_pixel = 1;
            color = 12'h257;
            if (text_pixel(panel_ch,panel_x[3:1],y[3:1] - 3'd4))
                color = y < 200 && game_over ? 12'hf88 : 12'hfff;
        end
        for (integer effect = 0; effect < 6; effect = effect + 1) begin
            if (split_visible[effect]) begin
                overlay_pixel = 1;
                color = split_color[12*effect +: 12];
            end
            if (sparks[effect] || slash_flash[effect]) begin
                overlay_pixel = 1;
                color = slash_flash[effect] ? 12'hfff : fruit_fill(cut_style[2*effect +: 2]);
            end
            if (popup_visible[effect]) begin
                overlay_pixel = 1;
                color = 12'hfff;
            end
        end
        if (y < 30) begin
            overlay_pixel = 1;
            color = 12'h012;
            if (combo_bonus && x >= 400 && x < 512) color = 12'h153;
            if (y >= 8 && y < 22 && text_pixel(hud_ch,x[3:1],y[3:1] - 3'd4)) color = 12'hdef;
        end
        if (flash_border) begin
            overlay_pixel = 1;
            color = 12'hf22;
        end
        if (|trail_pixel) begin
            overlay_pixel = 1;
            if (trail_pixel[0]) color = trail_energy > 7 ? 12'h9ef : 12'h58c;
            else if (trail_pixel[1]) color = 12'h5bd;
            else if (trail_pixel[2]) color = 12'h387;
            else color = 12'h245;
        end
        if (cursor_visible && cursor_glow) begin
            overlay_pixel = 1;
            color = cursor_core ? 12'hfff : cursor_dot ? 12'h5df : 12'h148;
        end
    end
endmodule
