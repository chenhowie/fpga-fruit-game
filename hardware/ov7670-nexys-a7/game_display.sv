`timescale 1ns/1ps
module game_display (
    input wire [9:0] x, y,
    input wire playing, game_over, cursor_visible,
    input wire [2:0] target_active, bomb,
    input wire [29:0] target_x,
    input wire [26:0] target_y,
    input wire [9:0] cursor_x,
    input wire [8:0] cursor_y,
    input wire [1:0] lives, combo, difficulty,
    input wire [11:0] score, best,
    output reg [11:0] color,
    output reg overlay_pixel
);
    localparam [87:0] SCORE_LABEL = "SCORE      ";
    localparam [87:0] BEST_LABEL  = "BEST       ";
    localparam [87:0] LIFE_LABEL  = "LIFE       ";
    localparam [87:0] COMBO_LABEL = "COMBO      ";
    localparam [87:0] SPEED_LABEL = "LEVEL      ";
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
        wire [11:0] fruit_fill = slot == 0 ? 12'hf83 : slot == 1 ? 12'h8d2 : 12'hf4b;
        wire [11:0] fruit_edge = slot == 0 ? 12'hb41 : slot == 1 ? 12'h481 : 12'ha25;
        assign target_visible[slot] = target_active[slot] && (body || stem);
        assign target_color[12*slot +: 12] = stem ? (bomb[slot] ? 12'hff3 : 12'h6e3) :
            bomb[slot] ? (bomb_mark ? 12'hfab : diagonal > 29 ? 12'ha34 : 12'h323) :
            diagonal > 29 ? fruit_edge : fruit_fill;
    end
    wire [9:0] cursor_dx = x >= cursor_x ? x - cursor_x : cursor_x - x;
    wire [9:0] cursor_dy = y >= {1'b0,cursor_y} ? y - {1'b0,cursor_y} : {1'b0,cursor_y} - y;
    wire cursor = cursor_visible &&
                  ((cursor_dx <= 1 && cursor_dy <= 10) || (cursor_dy <= 1 && cursor_dx <= 10));
    wire cursor_border = cursor_visible &&
                         ((cursor_dx <= 2 && cursor_dy <= 11) || (cursor_dy <= 2 && cursor_dx <= 11));

    // HUD cells use 2x2 pixels per glyph dot, with eight dots per cell.
    wire [5:0] hud_cell = x[9:4];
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
            18,19,20,21: hud_ch = LIFE_LABEL[87-8*(hud_cell-18) -: 8];
            22: hud_ch = digit({2'b0,lives});
            24,25,26,27,28: hud_ch = COMBO_LABEL[87-8*(hud_cell-24) -: 8];
            29: hud_ch = digit({2'b0,combo});
            31,32,33,34,35: hud_ch = SPEED_LABEL[87-8*(hud_cell-31) -: 8];
            36: hud_ch = digit({2'b0,difficulty} + 4'd1);
            default: ;
        endcase

        panel_ch = " ";
        if (panel_x < 176) begin
            if (y >= 184 && y < 198)
                panel_ch = game_over ? OVER_LABEL[87-8*panel_cell -: 8] : READY_LABEL[87-8*panel_cell -: 8];
            else if (y >= 216 && y < 230) panel_ch = START_LABEL[87-8*panel_cell -: 8];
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
        if (y < 30) begin
            overlay_pixel = 1;
            color = 12'h012;
            if (y >= 8 && y < 22 && text_pixel(hud_ch,x[3:1],y[3:1] - 3'd4)) color = 12'hdef;
        end
        if (cursor_border) begin
            overlay_pixel = 1;
            color = cursor ? 12'hff0 : 12'h000;
        end
    end
endmodule
