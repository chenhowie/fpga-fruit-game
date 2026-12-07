`timescale 1ns/1ps
module fruit_best_flash #(
    parameter integer HALF_PERIOD = 8,
    parameter integer POWERUP_CYCLES = 25000
) (
    input wire clk, enabled,
    input wire [35:0] game_best,
    output reg loaded = 0,
    output reg [35:0] saved_best = 0,
    output wire flash_cs_n, flash_sck, flash_mosi,
    input wire flash_miso
);
    // Reserve the top 64 KiB on a supported 16 MiB chip. Each aligned record
    // is programmed once into erased bytes. This controller never erases flash.
    localparam [3:0] BOOT=0, IDENTIFY=1, ID_RESULT=2, SCAN=3, SCAN_RESULT=4,
                     READY=5, ENABLE_WRITE=6, PROGRAM=7, STATUS=8, STATUS_RESULT=9,
                     READ_BACK=10, READ_BACK_RESULT=11, STOPPED=12;
    reg [3:0] state = BOOT;
    reg [31:0] boot_wait = 0;
    reg [12:0] record_index = 0;
    reg [14:0] status_checks = 0;
    reg [35:0] programming = 0;
    wire [23:0] address = {8'hff,record_index,3'b000};
    wire transaction_ready, transaction_done;
    wire [63:0] rx;
    reg transaction;
    reg [6:0] bits;
    reg [95:0] tx;

    function automatic [11:0] crc12(input [35:0] scores);
        reg [11:0] accum;
        begin
            accum = 12'hfff;
            for (integer i = 35; i >= 0; i--)
                accum = {accum[10:0],1'b0} ^ ((accum[11] ^ scores[i]) ? 12'h80f : 12'd0);
            crc12 = accum;
        end
    endfunction

    function automatic valid_scores(input [35:0] scores);
        begin
            valid_scores = 1;
            for (integer i = 0; i < 9; i++)
                if (scores[4*i +: 4] > 9) valid_scores = 0;
        end
    endfunction

    function automatic [35:0] max_scores(input [35:0] a, b);
        for (integer i = 0; i < 3; i++)
            max_scores[12*i +: 12] = a[12*i +: 12] > b[12*i +: 12] ? a[12*i +: 12] : b[12*i +: 12];
    endfunction

    wire [63:0] program_record = {16'h4653,programming,crc12(programming)};
    wire [35:0] record_scores = rx[47:12];
    wire record_ok = rx[63:48] == 16'h4653 && rx[11:0] == crc12(record_scores) && valid_scores(record_scores);
    wire [35:0] best_to_save = max_scores(saved_best,game_best);
    // Standard SPI NOR commands on the supported board flash families.
    wire supported = rx[23:0] == 24'h20ba18 || rx[23:0] == 24'h20bb18 ||
                     rx[23:0] == 24'h012018 || rx[23:0] == 24'h016018 ||
                     rx[23:0] == 24'hef4018 || rx[23:0] == 24'hc22018;

    always @* begin
        transaction = 1;
        tx = 0;
        bits = 0;
        case (state)
            IDENTIFY: begin tx = {8'h9f,88'd0}; bits = 32; end
            SCAN, READ_BACK: begin tx = {8'h03,address,64'd0}; bits = 96; end
            ENABLE_WRITE: begin tx = {8'h06,88'd0}; bits = 8; end
            PROGRAM: begin tx = {8'h02,address,program_record}; bits = 96; end
            STATUS: begin tx = {8'h05,88'd0}; bits = 16; end
            default: transaction = 0;
        endcase
    end

    wire send = transaction && transaction_ready;
    score_spi #(.HALF_PERIOD(HALF_PERIOD)) spi (
        .clk(clk), .start(send), .payload(tx), .bit_count(bits), .ready(transaction_ready),
        .done(transaction_done), .received(rx), .cs_n(flash_cs_n),
        .sck(flash_sck), .mosi(flash_mosi), .miso(flash_miso)
    );

    always @(posedge clk) begin
        loaded <= 0;
        case (state)
            BOOT: if (enabled) begin
                if (boot_wait == POWERUP_CYCLES - 1) state <= IDENTIFY;
                else boot_wait <= boot_wait + 1'b1;
            end
            IDENTIFY: if (send) state <= ID_RESULT;
            ID_RESULT: if (transaction_done) state <= supported ? SCAN : STOPPED;
            SCAN: if (send) state <= SCAN_RESULT;
            SCAN_RESULT: if (transaction_done) begin
                if (rx == 64'hffffffffffffffff) begin
                    loaded <= 1;
                    state <= READY;
                end else begin
                    if (record_ok) saved_best <= max_scores(saved_best,record_scores);
                    if (&record_index) begin
                        loaded <= 1;
                        state <= STOPPED;
                    end else begin
                        record_index <= record_index + 1'b1;
                        state <= SCAN;
                    end
                end
            end
            READY: if (best_to_save != saved_best && valid_scores(best_to_save)) begin
                programming <= best_to_save;
                state <= ENABLE_WRITE;
            end
            ENABLE_WRITE: if (send) state <= PROGRAM;
            PROGRAM: if (send) begin
                status_checks <= 0;
                state <= STATUS;
            end
            STATUS: if (send) state <= STATUS_RESULT;
            STATUS_RESULT: if (transaction_done) begin
                if (!rx[0]) state <= READ_BACK;
                else if (&status_checks) state <= STOPPED;
                else begin
                    status_checks <= status_checks + 1'b1;
                    state <= STATUS;
                end
            end
            READ_BACK: if (send) state <= READ_BACK_RESULT;
            READ_BACK_RESULT: if (transaction_done) begin
                if (rx == program_record) begin
                    saved_best <= programming;
                    if (&record_index) state <= STOPPED;
                    else begin
                        record_index <= record_index + 1'b1;
                        state <= SCAN;
                    end
                end else state <= STOPPED;
            end
            default: state <= STOPPED;
        endcase
    end
endmodule

module score_spi #(parameter integer HALF_PERIOD = 8) (
    input wire clk, start,
    input wire [95:0] payload,
    input wire [6:0] bit_count,
    output wire ready,
    output reg done = 0,
    output reg [63:0] received = 0,
    output reg cs_n = 1, sck = 0,
    output wire mosi,
    input wire miso
);
    localparam integer COUNT_WIDTH = $clog2(2*HALF_PERIOD + 1);
    reg [COUNT_WIDTH-1:0] delay_count = 0;
    reg [6:0] remaining = 0;
    reg [95:0] out_bits = 0;

    assign ready = cs_n && delay_count == 0;
    assign mosi = out_bits[95];

    always @(posedge clk) begin
        done <= 0;
        if (delay_count != 0) delay_count <= delay_count - 1'b1;
        if (start && ready) begin
            out_bits <= payload;
            received <= 0;
            remaining <= bit_count;
            delay_count <= COUNT_WIDTH'(HALF_PERIOD - 1);
            cs_n <= 0;
        end else if (!cs_n && delay_count == 0) begin
            delay_count <= COUNT_WIDTH'(HALF_PERIOD - 1);
            if (!sck) begin
                sck <= 1;
                received <= {received[62:0],miso};
            end else begin
                sck <= 0;
                out_bits <= {out_bits[94:0],1'b0};
                remaining <= remaining - 1'b1;
                if (remaining == 1) begin
                    cs_n <= 1;
                    done <= 1;
                    delay_count <= COUNT_WIDTH'(2*HALF_PERIOD);
                end
            end
        end
    end
endmodule
