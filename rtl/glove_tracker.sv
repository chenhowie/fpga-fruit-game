`timescale 1ns/1ps

module glove_tracker #(
    parameter int FRAME_WIDTH  = 320,
    parameter int FRAME_HEIGHT = 240,
    parameter int MIN_PIXELS   = 16,
    parameter bit SATURATED_RED_ONLY = 1'b0,
    localparam int X_BITS = (FRAME_WIDTH  > 1) ? $clog2(FRAME_WIDTH)  : 1,
    localparam int Y_BITS = (FRAME_HEIGHT > 1) ? $clog2(FRAME_HEIGHT) : 1
) (
    input  logic              clk,
    input  logic              rst,
    input  logic              pixel_valid,
    input  logic [X_BITS-1:0] pixel_x,
    input  logic [Y_BITS-1:0] pixel_y,
    input  logic [11:0]       pixel_rgb,
    input  logic [3:0]        red_min,
    input  logic [3:0]        red_delta,
    input  logic              frame_end,
    output logic              frame_ready,
    output logic              pixel_match,
    output logic              result_valid,
    output logic              hand_present,
    output logic [X_BITS-1:0] hand_x,
    output logic [Y_BITS-1:0] hand_y
);
    localparam int COUNT_BITS = $clog2(FRAME_WIDTH * FRAME_HEIGHT + 1);
    localparam int SUM_BITS = COUNT_BITS + ((X_BITS > Y_BITS) ? X_BITS : Y_BITS);

    logic [4:0] red, green, blue, delta;
    logic [COUNT_BITS-1:0] count, next_count;
    logic [SUM_BITS-1:0] sum_x, sum_y, next_sum_x, next_sum_y;
    logic enough_pixels, start_division;
    logic x_busy, y_busy, x_done, y_done;
    logic [SUM_BITS-1:0] quotient_x, quotient_y;

    // Widen the channels before adding the threshold: e.g. 15 + 3 must
    // compare as 18, even though each RGB444 channel is only four bits.
    assign red   = {1'b0, pixel_rgb[11:8]};
    assign green = {1'b0, pixel_rgb[7:4]};
    assign blue  = {1'b0, pixel_rgb[3:0]};
    assign delta = {1'b0, red_delta};
    // The board enables this ratio check to reject less saturated skin tones.
    // The concatenations double the 4-bit channels without overflow.
    assign pixel_match = pixel_valid && red >= {1'b0, red_min} &&
                         red > green && red > blue &&
                         red >= green + delta && red >= blue + delta &&
                         (!SATURATED_RED_ONLY ||
                          (red >= {green[3:0], 1'b0} && red >= {blue[3:0], 1'b0}));

    // Include the current pixel when frame_end and pixel_valid coincide.
    assign next_count = count + COUNT_BITS'(pixel_match);
    assign next_sum_x = sum_x + (pixel_match ? SUM_BITS'(pixel_x) : '0);
    assign next_sum_y = sum_y + (pixel_match ? SUM_BITS'(pixel_y) : '0);
    assign enough_pixels = (next_count != '0) && (next_count >= COUNT_BITS'(MIN_PIXELS));
    assign frame_ready = !(x_busy || y_busy || x_done || y_done);
    assign start_division = frame_end && frame_ready && enough_pixels;

    unsigned_divider #(.WIDTH(SUM_BITS)) divide_x (
        .clk(clk), .rst(rst), .start(start_division),
        .numerator(next_sum_x), .denominator(SUM_BITS'(next_count)),
        .busy(x_busy), .done(x_done), .quotient(quotient_x)
    );

    unsigned_divider #(.WIDTH(SUM_BITS)) divide_y (
        .clk(clk), .rst(rst), .start(start_division),
        .numerator(next_sum_y), .denominator(SUM_BITS'(next_count)),
        .busy(y_busy), .done(y_done), .quotient(quotient_y)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            count        <= '0;
            sum_x        <= '0;
            sum_y        <= '0;
            result_valid <= 1'b0;
            hand_present <= 1'b0;
            hand_x       <= '0;
            hand_y       <= '0;
        end else begin
            result_valid <= 1'b0;

            // The next frame can accumulate pixels while the previous
            // frame's dividers work on their saved inputs.
            if (frame_end) begin
                count <= '0;
                sum_x <= '0;
                sum_y <= '0;
            end else begin
                count <= next_count;
                sum_x <= next_sum_x;
                sum_y <= next_sum_y;
            end

            if (x_done && y_done) begin
                result_valid <= 1'b1;
                hand_present <= 1'b1;
                hand_x       <= quotient_x[X_BITS-1:0];
                hand_y       <= quotient_y[Y_BITS-1:0];
            end else if (frame_end && frame_ready && !enough_pixels) begin
                result_valid <= 1'b1;
                hand_present <= 1'b0;
                hand_x       <= '0;
                hand_y       <= '0;
            end
        end
    end
endmodule
