`timescale 1ns/1ps

module camera_vga (
    input wire cam_clk, cam_reset, pixel_valid, frame_end, frame_ok,
    input wire [9:0] pixel_x,
    input wire [8:0] pixel_y,
    input wire [11:0] pixel_rgb,
    input wire vga_clk, overlay_pixel,
    input wire [11:0] game_rgb,
    input wire [2:0] camera_tint,
    output wire [9:0] scan_x, scan_y,
    output wire frame_tick,
    output wire [11:0] vga_rgb,
    output reg vga_hsync = 1,
    output reg vga_vsync = 1
);
    // Transfer ownership of a full frame during VGA vertical blanking.
    // The camera can reclaim the released bank up to its next first pixel.
    reg published_bank = 0;
    reg display_bank = 0;
    reg frame_started = 0;
    reg capturing = 0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] display_sync = 0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] published_sync = 0;

    wire [16:0] camera_row = {9'b0, pixel_y[8:1]};
    wire [16:0] write_address = (camera_row << 8) + (camera_row << 6)
                               + {8'b0, pixel_x[9:1]};
    wire bank_available = display_sync[1] == published_bank;
    wire take_first_pixel = !frame_started && bank_available;
    wire write_enable = !cam_reset && !frame_end && pixel_valid &&
                        (capturing || take_first_pixel) && !pixel_x[0] && !pixel_y[0];

    always @(posedge cam_clk) begin
        display_sync <= {display_sync[0], display_bank};
        if (cam_reset) begin
            published_bank <= 0;
            frame_started <= 0;
            capturing <= 0;
        end else if (frame_end) begin
            if (capturing && frame_ok) published_bank <= !published_bank;
            frame_started <= 0;
            capturing <= 0;
        end else if (pixel_valid && !frame_started) begin
            frame_started <= 1;
            capturing <= bank_available;
        end
    end

    reg [9:0] x = 0, y = 0;
    reg showing_camera = 0;
    reg delayed_active = 0;
    reg [11:0] test_color = 0;
    reg [11:0] delayed_game_rgb = 0;
    reg delayed_overlay = 0;
    reg [2:0] delayed_tint = 0;
    assign scan_x = x;
    assign scan_y = y;
    assign frame_tick = x == 0 && y == 480;
    wire active = x < 640 && y < 480;
    // Reverse the downsampled camera columns and expand each pixel to 2x2.
    wire [8:0] view_x = 9'd319 - x[9:1];
    wire [16:0] display_row = {9'b0, y[8:1]};
    wire [16:0] read_address = (display_row << 8) + (display_row << 6) + {8'b0, view_x};
    wire read_enable = active && showing_camera && !overlay_pixel;
    wire [11:0] rgb_a, rgb_b;

    camera_frame_ram buffer_a (
        .write_clk(cam_clk), .write_enable(write_enable && published_bank),
        .write_address(write_address), .write_rgb(pixel_rgb),
        .read_clk(vga_clk), .read_enable(read_enable && !display_bank),
        .read_address(read_address), .read_rgb(rgb_a)
    );
    camera_frame_ram buffer_b (
        .write_clk(cam_clk), .write_enable(write_enable && !published_bank),
        .write_address(write_address), .write_rgb(pixel_rgb),
        .read_clk(vga_clk), .read_enable(read_enable && display_bank),
        .read_address(read_address), .read_rgb(rgb_b)
    );

    always @(posedge vga_clk) begin
        published_sync <= {published_sync[0], published_bank};
        delayed_active <= active;
        delayed_game_rgb <= game_rgb;
        delayed_overlay <= overlay_pixel;
        delayed_tint <= camera_tint;
        vga_hsync <= !(x >= 656 && x < 752);
        vga_vsync <= !(y >= 490 && y < 492);
        if (x < 160) test_color <= 12'hF00;
        else if (x < 320) test_color <= 12'h0F0;
        else if (x < 480) test_color <= 12'h00F;
        else test_color <= 12'hFFF;

        if (y >= 480 && published_sync[1] != display_bank) begin
            display_bank <= published_sync[1];
            showing_camera <= 1;
        end

        if (x == 799) begin
            x <= 0;
            y <= (y == 524) ? 10'd0 : y + 1'b1;
        end else x <= x + 1'b1;
    end

    function automatic [3:0] mix_channel(input [3:0] channel, tint, input high_mix);
        reg [5:0] sum;
        begin
            // White/red wash at 1/2 or 1/4 intensity. No video state changes.
            sum = high_mix ? ({2'b0,channel} + {2'b0,tint}) << 1 :
                  {2'b0,channel} + {1'b0,channel,1'b0} + {2'b0,tint};
            mix_channel = sum[5:2];
        end
    endfunction
    wire [11:0] raw_rgb = display_bank ? rgb_b : rgb_a;
    wire high_mix = delayed_tint[0];
    wire [3:0] tint_gb = delayed_tint[2] ? 4'd0 : 4'd15;
    wire [11:0] tinted_rgb = delayed_tint == 0 ? raw_rgb :
        {mix_channel(raw_rgb[11:8],4'd15,high_mix),
         mix_channel(raw_rgb[7:4],tint_gb,high_mix),
         mix_channel(raw_rgb[3:0],tint_gb,high_mix)};
    assign vga_rgb = !delayed_active ? 12'b0 :
                     delayed_overlay ? delayed_game_rgb :
                     !showing_camera ? test_color : tinted_rgb;
endmodule

module camera_frame_ram (
    input wire write_clk, write_enable,
    input wire [16:0] write_address,
    input wire [11:0] write_rgb,
    input wire read_clk, read_enable,
    input wire [16:0] read_address,
    output reg [11:0] read_rgb
);
    (* ram_style = "block" *) reg [11:0] pixels [0:76799];

    always @(posedge write_clk)
        if (write_enable) pixels[write_address] <= write_rgb;

    always @(posedge read_clk)
        if (read_enable) read_rgb <= pixels[read_address];
endmodule
