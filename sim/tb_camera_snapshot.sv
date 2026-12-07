`timescale 1ns/1ps
module tb_camera_snapshot;
    localparam BIT_CYCLES = 16;
    localparam BIT_TIME = 10 * BIT_CYCLES;
    reg clk = 0, cam_clk = 0, rx = 1, reset = 1;
    always #5 clk = !clk;
    always #13 cam_clk = !cam_clk;
    reg pixel_valid = 0, frame_end = 0, frame_ok = 0;
    reg [9:0] x = 0;
    reg [8:0] y = 0;
    reg [11:0] rgb = 0;
    wire tx;

    camera_snapshot #(.BIT_CYCLES(BIT_CYCLES)) dut (
        .clk100mhz(clk), .uart_rx(rx), .uart_tx(tx), .cam_clk(cam_clk),
        .cam_reset(reset), .pixel_valid(pixel_valid), .frame_end(frame_end),
        .frame_ok(frame_ok), .pixel_x(x), .pixel_y(y), .pixel_rgb(rgb)
    );

    task automatic write_uart(input [7:0] value);
        @(negedge clk);
        rx = 0;
        #BIT_TIME;
        for (int bit_no = 0; bit_no < 8; bit_no++) begin
            rx = value[bit_no];
            #BIT_TIME;
        end
        rx = 1;
        #BIT_TIME;
    endtask

    task automatic finish_frame(input bit ok);
        @(negedge cam_clk);
        frame_end = 1;
        frame_ok = ok;
        @(negedge cam_clk);
        frame_end = 0;
    endtask

    task automatic receive_uart(output reg [7:0] value);
        @(negedge tx);
        #(BIT_TIME + BIT_TIME/2);
        for (int bit_no = 0; bit_no < 8; bit_no++) begin
            value[bit_no] = tx;
            #BIT_TIME;
        end
        if (tx !== 1'b1) $fatal(1,"UART stop bit did not return high.");
    endtask

    reg [7:0] value;
    initial begin
        repeat (3) @(negedge cam_clk);
        reset = 0;
        write_uart("x");
        repeat (12) @(negedge cam_clk);
        if (dut.pending || dut.sending) $fatal(1,"An unrelated command requested a frame.");
        write_uart("c");
        repeat (12) @(negedge cam_clk);
        finish_frame(1); // Arm at a boundary rather than taking a partial frame.
        finish_frame(0); // Do not transmit a malformed frame.
        if (!dut.capturing || dut.sending) $fatal(1,"Malformed frame was accepted.");

        for (int row = 0; row < 120; row++) begin
            for (int col = 0; col < 160; col++) begin
                @(negedge cam_clk);
                pixel_valid = 1;
                x = 10'(col * 4);
                y = 9'(row * 4);
                rgb = {col[2:0],1'b0,row[2:0],1'b0,(col[1:0] ^ row[1:0]),2'b0};
            end
        end
        @(negedge cam_clk);
        pixel_valid = 0;
        finish_frame(1);

        receive_uart(value); if (value !== "O") $fatal(1,"Bad packet signature byte O.");
        receive_uart(value); if (value !== "V") $fatal(1,"Bad packet signature byte V.");
        receive_uart(value); if (value !== "7") $fatal(1,"Bad packet signature byte 7.");
        receive_uart(value); if (value !== "6") $fatal(1,"Bad packet signature byte 6.");
        for (int row = 0; row < 120; row++) begin
            for (int col = 0; col < 160; col++) begin
                receive_uart(value);
                if (value !== {col[2:0],row[2:0],(col[1:0] ^ row[1:0])})
                    $fatal(1,"Pixel mismatch at %0d,%0d: %02x.",col,row,value);
            end
        end
        $display("PASS USB UART command, malformed-frame rejection and all 19200 snapshot pixels");
        $finish;
    end

    initial begin
        #40_000_000;
        $fatal(1,"Snapshot test timed out.");
    end
endmodule
