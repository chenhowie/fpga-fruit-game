`timescale 1ns/1ps
module camera_tracker_top (
    input wire clk100mhz,
    input wire cam_pclk, cam_vsync, cam_href,
    input wire [7:0] cam_data,
    output wire cam_xclk, cam_reset_n, cam_pwdn,
    inout wire cam_sioc, cam_siod,
    output wire [6:0] led
);
    reg [2:0] xclk_counter = 0;
    always @(posedge clk100mhz) xclk_counter <= xclk_counter + 1'b1;
    assign cam_xclk = xclk_counter[2]; // 12.5 MHz
    assign cam_pwdn = 1'b0;

    wire scl_low, sda_low, configured, no_ack;
    (* ASYNC_REG = "TRUE" *) reg [1:0] sda_sync = '1;
    always @(posedge clk100mhz) sda_sync <= {sda_sync[0], cam_siod};
    assign cam_sioc = scl_low ? 1'b0 : 1'bz;
    assign cam_siod = sda_low ? 1'b0 : 1'bz;
    ov7670_init init_camera (
        .clk(clk100mhz), .reset_n(cam_reset_n),
        .scl_low(scl_low), .sda_low(sda_low), .sda(sda_sync[1]),
        .done(configured), .no_ack(no_ack)
    );

    (* ASYNC_REG = "TRUE" *) reg [2:0] config_sync = 0;
    always @(posedge cam_pclk) config_sync <= {config_sync[1:0], configured};
    wire reset_capture = !config_sync[2];
    wire pixel_valid, frame_end, frame_ok;
    wire [9:0] pixel_x, hand_x;
    wire [8:0] pixel_y, hand_y;
    wire [11:0] pixel_rgb;
    wire frame_ready, result_valid, hand_present;
    ov7670_capture capture (
        .clk(cam_pclk), .rst(reset_capture), .vsync(cam_vsync), .href(cam_href),
        .data(cam_data), .pixel_valid(pixel_valid), .frame_end(frame_end),
        .frame_ok(frame_ok), .pixel_x(pixel_x), .pixel_y(pixel_y), .pixel_rgb(pixel_rgb)
    );
    glove_tracker #(.FRAME_WIDTH(640), .FRAME_HEIGHT(480)) tracker (
        .clk(cam_pclk), .rst(reset_capture), .pixel_valid(pixel_valid),
        .pixel_x(pixel_x), .pixel_y(pixel_y), .pixel_rgb(pixel_rgb),
        .red_min(4'd8), .red_delta(4'd3), .frame_end(frame_end),
        .frame_ready(frame_ready), .pixel_match(),
        .result_valid(result_valid), .hand_present(hand_present),
        .hand_x(hand_x), .hand_y(hand_y)
    );

    reg valid_frame = 0;
    reg frame_toggle = 0;
    reg [3:0] result_lights = 0;
    always @(posedge cam_pclk) begin
        if (reset_capture) begin
            valid_frame <= 0;
            frame_toggle <= 0;
            result_lights <= 0;
        end else begin
            if (frame_end) begin
                valid_frame <= frame_ok && frame_ready;
                if (frame_ok && frame_ready) frame_toggle <= !frame_toggle;
                else result_lights <= 0;
            end
            if (result_valid && valid_frame) begin
                result_lights[0] <= hand_present;
                result_lights[1] <= hand_present && hand_x < 10'd213;
                result_lights[2] <= hand_present && hand_x >= 10'd213 && hand_x < 10'd427;
                result_lights[3] <= hand_present && hand_x >= 10'd427;
            end
        end
    end

    (* ASYNC_REG = "TRUE" *) reg [1:0] heartbeat_sync = 0;
    (* ASYNC_REG = "TRUE" *) reg [3:0] result_meta = 0, result_sync = 0;
    reg last_heartbeat = 0;
    reg live = 0;
    reg [26:0] idle_cycles = 0;
    always @(posedge clk100mhz) begin
        result_meta <= result_lights;
        result_sync <= result_meta;
        heartbeat_sync <= {heartbeat_sync[0], frame_toggle};
        last_heartbeat <= heartbeat_sync[1];
        if (last_heartbeat != heartbeat_sync[1]) begin
            idle_cycles <= 0;
            live <= 1;
        end else if (live) begin
            idle_cycles <= idle_cycles + 1'b1;
            if (idle_cycles == 27'd99_999_999) live <= 0;
        end
    end

    assign led[0] = configured;
    assign led[1] = live;
    assign led[5:2] = live ? result_sync : 4'b0;
    assign led[6] = no_ack;
endmodule
