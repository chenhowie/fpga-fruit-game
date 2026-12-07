`timescale 1ns/1ps

module ov7670_xclk (
    input wire clk100mhz,
    output wire xclk
);
    wire feedback_raw, feedback, clock_raw, clock24;

    // 100 MHz * 12 = 1200 MHz VCO; /50 gives the sensor's 24 MHz clock.
    PLLE2_BASE #(
        .CLKIN1_PERIOD(10.0),
        .DIVCLK_DIVIDE(1),
        .CLKFBOUT_MULT(12),
        .CLKOUT0_DIVIDE(50)
    ) sensor_pll (
        .CLKIN1(clk100mhz), .RST(1'b0), .PWRDWN(1'b0),
        .CLKFBIN(feedback), .CLKFBOUT(feedback_raw), .CLKOUT0(clock_raw)
    );
    BUFG feedback_buffer (.I(feedback_raw), .O(feedback));
    BUFG output_buffer (.I(clock_raw), .O(clock24));

    // Forward a clock using the output register at the camera pin.
    ODDR #(.DDR_CLK_EDGE("SAME_EDGE")) output_clock (
        .C(clock24), .CE(1'b1), .D1(1'b1), .D2(1'b0),
        .R(1'b0), .S(1'b0), .Q(xclk)
    );
endmodule
