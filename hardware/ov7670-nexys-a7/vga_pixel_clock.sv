`timescale 1ns/1ps

module vga_pixel_clock (
    input wire clk100mhz,
    output wire pixel_clk
);
    wire feedback_raw, feedback, pixel_raw;
    // 100 MHz / 5 * 31.5 = 630 MHz VCO. 630 MHz / 25 = 25.2 MHz.
    MMCME2_BASE #(
        .CLKIN1_PERIOD(10.0),
        .DIVCLK_DIVIDE(5),
        .CLKFBOUT_MULT_F(31.5),
        .CLKOUT0_DIVIDE_F(25.0)
    ) clock_manager (
        .CLKIN1(clk100mhz), .RST(1'b0), .PWRDWN(1'b0),
        .CLKFBIN(feedback), .CLKFBOUT(feedback_raw), .CLKOUT0(pixel_raw)
    );
    BUFG feedback_buffer (.I(feedback_raw), .O(feedback));
    BUFG pixel_buffer (.I(pixel_raw), .O(pixel_clk));
endmodule
