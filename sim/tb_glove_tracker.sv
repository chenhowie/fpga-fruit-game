`timescale 1ns/1ps

module tb_glove_tracker #(
    parameter bit SATURATED_RED_ONLY = 1'b0
);
    localparam logic [11:0] GLOVE = 12'hf21;
    localparam logic [11:0] GRAY  = 12'h888;

    logic clk = 1'b0;
    logic rst = 1'b1;
    logic pixel_valid = 1'b0;
    logic [8:0] pixel_x = '0;
    logic [7:0] pixel_y = '0;
    logic [11:0] pixel_rgb = '0;
    logic [3:0] red_min = 4'd8;
    logic [3:0] red_delta = 4'd3;
    logic frame_end = 1'b0;
    logic frame_ready;
    logic pixel_match;
    logic result_valid;
    logic hand_present;
    logic [8:0] hand_x;
    logic [7:0] hand_y;
    int cycle = 0;
    int frame_end_cycle = 0;

    always #5 clk = ~clk;

    glove_tracker #(.SATURATED_RED_ONLY(SATURATED_RED_ONLY)) dut (.*);

    always @(posedge clk) begin
        cycle++;
        if (!rst && frame_end && frame_ready)
            frame_end_cycle = cycle;
    end

    task automatic drive_pixel(
        input int x,
        input int y,
        input logic [11:0] rgb,
        input logic match_expected,
        input logic valid_pixel = 1'b1,
        input logic last_pixel = 1'b0
    );
        @(negedge clk);
        pixel_valid = valid_pixel;
        pixel_x = 9'(x);
        pixel_y = 8'(y);
        pixel_rgb = rgb;
        frame_end = last_pixel;
        if (last_pixel && frame_ready !== 1'b1)
            $fatal(1, "Tracker was busy at frame end");
        #1;
        if (pixel_match !== match_expected)
            $fatal(1, "Pixel (%0d,%0d), RGB %h: expected mask %b, got %b",
                   x, y, rgb, match_expected, pixel_match);
    endtask

    task automatic expect_result(
        input string scenario,
        input logic present_expected,
        input int x_expected,
        input int y_expected
    );
        int wait_cycles;
        @(negedge clk);
        pixel_valid = 1'b0;
        frame_end = 1'b0;
        wait_cycles = 1;
        while ((result_valid !== 1'b1) && (wait_cycles < 40)) begin
            @(negedge clk);
            wait_cycles++;
        end
        if (result_valid !== 1'b1)
            $fatal(1, "%s: result timed out", scenario);
        if ((hand_present !== present_expected) ||
            (hand_x !== 9'(x_expected)) || (hand_y !== 8'(y_expected)))
            $fatal(1, "%s: expected present=%b (%0d,%0d), got present=%b (%0d,%0d)",
                   scenario, present_expected, x_expected, y_expected,
                   hand_present, hand_x, hand_y);
        if (cycle - frame_end_cycle != (present_expected ? 27 : 0))
            $fatal(1, "%s: unexpected result latency of %0d cycles",
                   scenario, cycle - frame_end_cycle);
        $display("PASS %s: present=%b x=%0d y=%0d latency=%0d cycles",
                 scenario, hand_present, hand_x, hand_y, cycle - frame_end_cycle);
        @(negedge clk);
        if (result_valid !== 1'b0)
            $fatal(1, "%s: result_valid must last one clock", scenario);
    endtask

    initial begin
        if ($test$plusargs("vcd")) begin
            $dumpfile("glove_tracker.vcd");
            $dumpvars(0, tb_glove_tracker);
        end

        repeat (3) @(negedge clk);
        if ({result_valid, hand_present, hand_x, hand_y} !== '0)
            $fatal(1, "Outputs failed to reset");
        rst = 1'b0;

        for (int y = 20; y < 24; y++) begin
            for (int x = 10; x < 14; x++)
                drive_pixel(x, y, GLOVE, 1'b1, 1'b1, x == 13 && y == 23);
        end
        // Begin the next frame while the previous result is being computed.
        drive_pixel(100, 80, GLOVE, 1'b1);
        expect_result("first rectangle (including last pixel)", 1'b1, 11, 21);

        // Fifteen extra pixels plus the one sent while busy make sixteen.
        for (int x = 101; x <= 115; x++)
            drive_pixel(x, 80, SATURATED_RED_ONLY ? 12'h843 : 12'h853, 1'b1);
        drive_pixel(0, 0, GLOVE, 1'b0, 1'b0, 1'b1);
        expect_result("next frame accumulated during division", 1'b1, 107, 80);

        for (int x = 0; x < 15; x++)
            drive_pixel(x, 0, GLOVE, 1'b1);
        drive_pixel(15, 0, 12'haf0, 1'b0);
        drive_pixel(16, 0, 12'hf0f, 1'b0);
        drive_pixel(17, 0, 12'h753, 1'b0);
        drive_pixel(18, 0, 12'h863, 1'b0, 1'b1, 1'b1);
        expect_result("below minimum pixel count", 1'b0, 0, 0);

        drive_pixel(319, 239, GRAY, 1'b0, 1'b1, 1'b1);
        expect_result("no glove", 1'b0, 0, 0);

        for (int y = 0; y < 240; y++) begin
            for (int x = 0; x < 320; x++)
                drive_pixel(x, y, GLOVE, 1'b1, 1'b1, x == 319 && y == 239);
        end
        expect_result("full 320x240 frame", 1'b1, 159, 119);

        for (int x = 304; x < 320; x++)
            drive_pixel(x, 239, GLOVE, 1'b1, 1'b1, x == 319);
        expect_result("bottom-right target and frame counter cleared", 1'b1, 311, 239);

        if (SATURATED_RED_ONLY) begin
            // Each of these skin-like colors passed the original delta check.
            for (int x = 100; x < 132; x++)
                drive_pixel(x, 90, 12'hda9, 1'b0, 1'b1, x == 131);
            expect_result("skin-toned region alone", 1'b0, 0, 0);

            for (int x = 200; x < 248; x++)
                drive_pixel(x, 140, x[0] ? 12'hc86 : 12'ha64, 1'b0);
            drive_pixel(248, 140, 12'hf7a, 1'b0); // Pink cast: too much blue.
            drive_pixel(249, 140, 12'hf80, 1'b0); // Doubling green must not wrap.
            for (int x = 20; x < 36; x++)
                drive_pixel(x, 30, GLOVE, 1'b1, 1'b1, x == 35);
            expect_result("glove centroid with skin-toned distractors", 1'b1, 27, 30);
        end

        $display("PASS all glove_tracker tests");
        $finish;
    end

    initial begin
        #2_000_000;
        $fatal(1, "Testbench timeout");
    end
endmodule
