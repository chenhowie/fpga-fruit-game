`timescale 1ns/1ps

module tb_ov7670_init;
    reg clk = 0;
    always #5 clk = !clk;

    tri1 scl, sda;
    wire scl_low, sda_low, done;
    assign scl = scl_low ? 1'b0 : 1'bz;
    assign sda = sda_low ? 1'b0 : 1'bz;

    ov7670_init #(.STARTUP_CYCLES(20), .TICK_CYCLES(8)) dut (
        .clk(clk), .reset_n(), .scl_low(scl_low), .sda_low(sda_low),
        .sda(sda), .done(done), .no_ack()
    );

    integer writes = 0;
    integer edges = 0;
    reg in_write = 0;
    reg [23:0] packet = 0;

    always @(negedge sda) if (scl) begin
        in_write = 1;
        edges = 0;
        packet = 0;
    end

    always @(posedge scl) if (in_write) begin
        if (edges < 27 && edges % 9 != 8) packet = {packet[22:0],sda};
        edges = edges + 1;
    end

    always @(posedge sda) if (in_write && scl) begin
        if (edges != 28 || packet[23:16] !== 8'h42)
            $fatal(1,"Malformed SCCB write %0d", writes);
        case (writes)
             0: if (packet[15:0] !== 16'h1280) $fatal(1,"Expected reset first");
             1: if (packet[15:0] !== 16'h1140) $fatal(1,"Expected direct XCLK");
             2: if (packet[15:0] !== 16'h6b0a) $fatal(1,"Expected PLL bypass");
             7: if (packet[15:0] !== 16'h40d0) $fatal(1,"Expected RGB565");
            10: if (packet[15:0] !== 16'h131d) $fatal(1,"AWB enabled before the gains were set");
            32: if (packet[15:0] !== 16'h3b12) $fatal(1,"Expected fixed frame cadence");
            33: if (packet[15:0] !== 16'h6f9f) $fatal(1,"Expected AWB control");
            34: if (packet[15:0] !== 16'h6a40) $fatal(1,"Expected initial green gain");
            35: if (packet[15:0] !== 16'h0140) $fatal(1,"Expected initial blue gain");
            36: if (packet[15:0] !== 16'h0260) $fatal(1,"Expected initial red gain");
            37: if (packet[15:0] !== 16'h4138) $fatal(1,"Expected AWB gain control");
            38: if (packet[15:0] !== 16'h131f) $fatal(1,"Expected AWB to be enabled");
            39: if (packet[15:0] !== 16'h1140) $fatal(1,"Expected final CLKRC rewrite");
            default: ;
        endcase
        writes = writes + 1;
        in_write = 0;
    end

    initial begin
        wait(done);
        if (writes != 40) $fatal(1,"Expected 40 SCCB writes, got %0d", writes);
        $display("PASS OV7670 30 fps register writes AWB setup and RGB565 clock rewrite");
        $finish;
    end

    initial begin
        #1_000_000;
        $fatal(1,"OV7670 init timed out");
    end
endmodule
