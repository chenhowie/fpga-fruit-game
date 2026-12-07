`timescale 1ns/1ps
module game_audio (
    input wire clk,
    input wire [1:0] sound,
    input wire rush_tick, final_seconds,
    output wire audio_pwm,
    output wire audio_enable
);
    reg [21:0] duration = 0;
    reg [15:0] timer = 0;
    reg [15:0] period = 0;
    reg wave = 0;
    reg [1:0] previous_sound = 0;

    always @(posedge clk) begin
        previous_sound <= sound;
        if (sound != 0 && previous_sound == 0) begin
            duration <= sound == 3 ? 22'd4_000_000 : 22'd1_900_000;
            period <= sound == 1 ? 16'd12600 : sound == 2 ? 16'd26250 : 16'd42000;
            timer <= 0;
            wave <= 0;
        end else if (rush_tick && duration == 0) begin
            duration <= 22'd850_000;
            period <= final_seconds ? 16'd8300 : 16'd10500;
            timer <= 0;
            wave <= 0;
        end else if (duration != 0) begin
            duration <= duration - 1'b1;
            if (timer == period - 1'b1) begin
                timer <= 0;
                wave <= !wave;
            end else timer <= timer + 1'b1;
        end
    end
    assign audio_enable = duration != 0;
    // The board audio input is pulled up. Drive low or release it.
    assign audio_pwm = audio_enable && !wave ? 1'b0 : 1'bz;
endmodule
