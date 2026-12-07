`timescale 1ns/1ps
module tb_fruit_textures;
    reg clk = 0;
    always #5 clk = !clk;
    reg enabled = 1;
    reg [1:0] kind = 0;
    reg [2:0] view = 0;
    reg [4:0] u = 0, v = 0;
    wire opaque;
    wire [11:0] rgb;

    fruit_sprite_rom #(
        .SPRITE_FILE("hardware/ov7670-nexys-a7/fruit_sprites.mem"),
        .PALETTE_FILE("hardware/ov7670-nexys-a7/fruit_sprite_palette.mem")
    ) fruit (
        .clk(clk), .enable(enabled), .kind(kind), .view(view), .u(u), .v(v),
        .opaque(opaque), .rgb(rgb)
    );

    task automatic read_texel(input [1:0] style, input [2:0] angle, input [4:0] col,row);
        @(negedge clk);
        kind = style; view = angle; u = col; v = row;
        @(negedge clk);
    endtask

    reg [11:0] previous;
    reg changed;
    initial begin
        for (integer style=0; style<3; style++) begin
            read_texel(2'(style),0,0,0);
            if (opaque !== 0) $fatal(1,"The sprite corners must reveal the camera.");
            read_texel(2'(style),0,15,15);
            if (opaque !== 1 || (^rgb === 1'bx) || rgb == 0)
                $fatal(1,"The sprite center must be visible and colored.");
            case (style)
                0: if (!(rgb[11:8] > rgb[7:4] && rgb[11:8] > rgb[3:0]))
                    $fatal(1,"Cherry should have a red skin.");
                1: if (!(rgb[11:8] > rgb[7:4] && rgb[7:4] > rgb[3:0]))
                    $fatal(1,"Orange should have an orange skin.");
                2: if (!(rgb[7:4] > rgb[11:8] && rgb[7:4] > rgb[3:0]))
                    $fatal(1,"Watermelon should have a green skin.");
            endcase
            previous = rgb;
            changed = 0;
            for (integer angle=1; angle<8; angle++) begin
                read_texel(2'(style),3'(angle),15,15);
                if (rgb != previous) changed = 1;
            end
            if (!changed) $fatal(1,"The animated view must affect the pixel palette.");
        end
        enabled = 0;
        @(negedge clk);
        if (opaque) $fatal(1,"The disabled sprite ROM output must be transparent.");
        $display("PASS Blender sprite ROM transparency, palette and playable rotation frames");
        $finish;
    end
endmodule
