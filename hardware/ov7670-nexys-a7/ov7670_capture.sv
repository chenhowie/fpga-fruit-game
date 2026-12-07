`timescale 1ns/1ps
module ov7670_capture (
    input wire clk, rst, vsync, href,
    input wire [7:0] data,
    output wire pixel_valid, frame_end, frame_ok,
    output wire [9:0] pixel_x,
    output wire [8:0] pixel_y,
    output wire [11:0] pixel_rgb
);
    reg previous_vsync, previous_href, synced, second_byte, bad_line;
    reg [7:0] high_byte;
    reg [9:0] x;
    reg [8:0] y;

    assign frame_end = !rst && synced && vsync && !previous_vsync;
    assign frame_ok = !bad_line && y == 9'd480 && !previous_href;
    assign pixel_valid = !rst && synced && !vsync && href && second_byte &&
                         x < 10'd640 && y < 9'd480;
    assign pixel_x = x;
    assign pixel_y = y;
    assign pixel_rgb = {high_byte[7:4], high_byte[2:0], data[7], data[4:1]};

    always @(posedge clk) begin
        if (rst) begin
            previous_vsync <= 0;
            previous_href <= 0;
            synced <= 0;
            x <= 0;
            y <= 0;
            second_byte <= 0;
            high_byte <= 0;
            bad_line <= 0;
        end else begin
            previous_vsync <= vsync;
            previous_href <= href && !vsync;
            if (vsync) begin
                synced <= 1;
                x <= 0;
                y <= 0;
                second_byte <= 0;
                bad_line <= 0;
            end else if (synced && href) begin
                if (second_byte) begin
                    if (x < 10'd640) x <= x + 1'b1;
                    else bad_line <= 1;
                end else high_byte <= data;
                second_byte <= !second_byte;
            end else if (previous_href && synced) begin
                if (x != 10'd640 || second_byte || y == 9'd480) bad_line <= 1;
                if (y < 9'd480) y <= y + 1'b1;
                x <= 0;
                second_byte <= 0;
            end
        end
    end
endmodule
