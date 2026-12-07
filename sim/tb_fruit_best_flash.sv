`timescale 1ns/1ps
module tb_fruit_best_flash;
    reg clk = 0;
    always #5 clk = !clk;
    reg reboot = 0;
    reg [35:0] first_game = 0, second_game = 0;
    wire [35:0] first_saved, second_saved;
    wire first_load, second_load, cs_first, cs_second, sck_first, sck_second, tx_first, tx_second;
    reg miso;
    fruit_best_flash #(.HALF_PERIOD(2), .POWERUP_CYCLES(2)) first (
        .clk(clk), .enabled(1'b1), .game_best(first_game), .loaded(first_load),
        .saved_best(first_saved), .flash_cs_n(cs_first), .flash_sck(sck_first),
        .flash_mosi(tx_first), .flash_miso(miso)
    );
    fruit_best_flash #(.HALF_PERIOD(2), .POWERUP_CYCLES(2)) second (
        .clk(clk), .enabled(reboot), .game_best(second_game), .loaded(second_load),
        .saved_best(second_saved), .flash_cs_n(cs_second), .flash_sck(sck_second),
        .flash_mosi(tx_second), .flash_miso(miso)
    );
    wire cs = reboot ? cs_second : cs_first;
    wire sck = reboot ? sck_second : sck_first;
    wire mosi = reboot ? tx_second : tx_first;
    reg [63:0] records [0:7];
    reg [95:0] shift = 0;
    reg [23:0] address = 0;
    localparam [23:0] ID = 24'h20ba18;
    reg [7:0] opcode = 0;
    reg write_enabled = 0;
    integer bits = 0, writes = 0, busy_checks = 0;
    wire [63:0] addressed_record = records[address[5:3]];

    always @(negedge cs) begin
        bits = 0;
        shift = 0;
        opcode = 0;
    end

    always @(posedge sck) if (!cs) begin
        shift = {shift[94:0],mosi};
        bits++;
        if (bits == 8) opcode = shift[7:0];
        if (bits == 32) address = shift[23:0];
    end

    always @* begin
        miso = 0;
        case (opcode)
            8'h9f: if (bits >= 8 && bits < 32) miso = ID[31-bits];
            8'h03: if (bits >= 32 && bits < 96) miso = addressed_record[95-bits];
            8'h05: if (bits == 15) miso = busy_checks != 0;
        endcase
    end

    always @(posedge cs) if (bits != 0) begin
        case (opcode)
            8'h9f: if (bits != 32) $fatal(1,"JEDEC ID length was wrong.");
            8'h03: if (bits != 96 || address[23:6] != 18'h3fc00 || address[2:0] != 0)
                $fatal(1,"Read went outside the aligned journal region.");
            8'h06: begin
                if (bits != 8 || busy_checks != 0) $fatal(1,"Bad write-enable command.");
                write_enabled = 1;
            end
            8'h02: begin
                if (!write_enabled || bits != 96 || address[23:6] != 18'h3fc00 ||
                    address[2:0] != 0 || records[address[5:3]] != 64'hffffffffffffffff)
                    $fatal(1,"Program must target a verified blank record.");
                records[address[5:3]] = shift[63:0];
                writes++;
                write_enabled = 0;
                busy_checks = 2;
            end
            8'h05: if (busy_checks > 0) busy_checks--;
            default: $fatal(1,"Unexpected flash command %h, no erase should be sent.",opcode);
        endcase
    end

    initial begin
        for (integer i=0; i<8; i++) records[i] = 64'hffffffffffffffff;
        records[0] = 64'h46ffffffffffffff; // Simulate an interrupted earlier write.
        wait(first_load);
        if (first_saved != 0) $fatal(1,"A torn record must not count as a score.");
        @(negedge clk); first_game = {12'h003,12'h031,12'h012};
        wait(first_saved == first_game);
        wait(first_load);
        if (writes != 1 || records[0] != 64'h46ffffffffffffff || records[1][63:48] != 16'h4653)
            $fatal(1,"Expected append-only record in the next erased slot.");
        @(negedge clk); reboot = 1;
        wait(second_load);
        if (second_saved != first_game) $fatal(1,"Power-up must restore the stored scores.");
        @(negedge clk); second_game = {12'h045,12'h006,12'h012};
        wait(second_saved == {12'h045,12'h031,12'h012});
        if (writes != 2 || records[2][63:48] != 16'h4653)
            $fatal(1,"The next record must preserve each mode's highest score.");
        $display("PASS SPI flash ID, power-up restore, torn-write recovery, append and readback verification");
        $finish;
    end

    initial begin
        #200000;
        $fatal(1,"Flash test timed out.");
    end
endmodule
