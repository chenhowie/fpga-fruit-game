`timescale 1ns/1ps
module ov7670_init #(
    parameter integer STARTUP_CYCLES = 2_000_000,
    parameter integer TICK_CYCLES = 500
)(
    input wire clk,
    output wire reset_n,
    output wire scl_low,
    output reg sda_low = 0,
    input wire sda,
    output reg done = 0,
    output reg no_ack = 0
);
    localparam [7:0] CLKRC_DIRECT = 8'h40;
    localparam integer LAST_SETTING = 39;

    // 100 MHz input: approximately 67 kHz bus and 20 ms power-up/reset waits.
    function automatic [15:0] setting(input integer index);
        case (index)
             0: setting = 16'h1280; // Software reset
             1: setting = {8'h11, CLKRC_DIRECT}; // Use the 24 MHz XCLK directly
             2: setting = 16'h6B0A; // PLL bypass
             3: setting = 16'h1204; // VGA, RGB
             4: setting = 16'h8C00; // Disable RGB444
             5: setting = 16'h0C00;
             6: setting = 16'h3E00;
             7: setting = 16'h40D0; // Full-range RGB565
             8: setting = 16'h1500; // Positive VSYNC and HREF
             9: setting = 16'h3A04; // Default byte sequence
            10: setting = 16'h131D; // Enable AEC/AGC; defer AWB until gains are initialized
            11: setting = 16'h1713;
            12: setting = 16'h1801;
            13: setting = 16'h32B6;
            14: setting = 16'h1902;
            15: setting = 16'h1A7A;
            16: setting = 16'h030A;
            17: setting = 16'h703A;
            18: setting = 16'h7135;
            19: setting = 16'h7211;
            20: setting = 16'h73F0;
            21: setting = 16'hA202;
            22: setting = 16'h0400; // CCIR601 timing
            23: setting = 16'h1438;
            24: setting = 16'h4FB3;
            25: setting = 16'h50B3;
            26: setting = 16'h5100;
            27: setting = 16'h523D;
            28: setting = 16'h53A7;
            29: setting = 16'h54E4;
            30: setting = 16'h3DC0;
            31: setting = 16'hB084;
            32: setting = 16'h3B12; // Disable night-mode frame stretching
            // Initialize the OV7670 automatic white-balance gains.
            33: setting = 16'h6F9F; // AWB control
            34: setting = 16'h6A40; // Green gain
            35: setting = 16'h0140; // Blue gain
            36: setting = 16'h0260; // Red gain
            37: setting = 16'h4138; // COM16: apply automatic white-balance gains
            38: setting = 16'h131F; // Enable AWB, AEC and AGC
            39: setting = {8'h11, CLKRC_DIRECT}; // Reapply CLKRC after RGB565 setup
            default: setting = 0;
        endcase
    endfunction

    typedef enum logic [3:0] {
        HOLD_RESET, WAIT_START, IDLE, START, BIT_LOW, BIT_SETUP, BIT_HIGH,
        STOP_LOW, STOP_SETUP, STOP_RAISE, STOP_RELEASE, FINISHED
    } bus_state_t;
    bus_state_t state = HOLD_RESET;
    integer timer = 0;
    integer index = 0;
    reg [23:0] message;
    reg [4:0] bit_index;
    reg [1:0] byte_index;
    reg address_ack = 0;

    assign reset_n = state != HOLD_RESET;
    assign scl_low = state == BIT_LOW || state == BIT_SETUP || state == STOP_LOW || state == STOP_SETUP;
    always @(posedge clk) begin
        if (state == HOLD_RESET || state == WAIT_START) begin
            if (timer == STARTUP_CYCLES - 1) begin
                timer <= 0;
                state <= (state == HOLD_RESET) ? WAIT_START : IDLE;
            end else timer <= timer + 1;
        end else if (state != FINISHED) begin
            if (timer == TICK_CYCLES - 1) begin
                timer <= 0;
                case (state)
                    IDLE: begin
                        message <= {8'h42, setting(index)};
                        bit_index <= 0;
                        byte_index <= 0;
                        sda_low <= 1;
                        state <= START;
                    end
                    START: state <= BIT_LOW;
                    BIT_LOW: begin
                        sda_low <= bit_index != 8 && !message[23];
                        state <= BIT_SETUP;
                    end
                    BIT_SETUP: state <= BIT_HIGH;
                    BIT_HIGH: begin
                        if (bit_index == 8) begin
                            if (byte_index == 0 && !sda) address_ack <= 1;
                            bit_index <= 0;
                            if (byte_index == 2) state <= STOP_LOW;
                            else begin
                                byte_index <= byte_index + 1'b1;
                                state <= BIT_LOW;
                            end
                        end else begin
                            message <= {message[22:0], 1'b0};
                            bit_index <= bit_index + 1'b1;
                            state <= BIT_LOW;
                        end
                    end
                    STOP_LOW: begin
                        sda_low <= 1;
                        state <= STOP_SETUP;
                    end
                    STOP_SETUP: state <= STOP_RAISE;
                    STOP_RAISE: begin
                        sda_low <= 0;
                        state <= STOP_RELEASE;
                    end
                    STOP_RELEASE: begin
                        if (index == LAST_SETTING) begin
                            done <= 1;
                            no_ack <= !address_ack;
                            state <= FINISHED;
                        end else begin
                            index <= index + 1;
                            state <= (index == 0) ? WAIT_START : IDLE;
                        end
                    end
                    default: state <= FINISHED;
                endcase
            end else timer <= timer + 1;
        end
    end
endmodule
