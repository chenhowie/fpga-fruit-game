`timescale 1ns/1ps

module camera_snapshot #(
    parameter integer BIT_CYCLES = 868 // 100 MHz / 115200 baud, rounded
)(
    input wire clk100mhz, uart_rx,
    output wire uart_tx,
    input wire cam_clk, cam_reset, pixel_valid, frame_end, frame_ok,
    input wire [9:0] pixel_x,
    input wire [8:0] pixel_y,
    input wire [11:0] pixel_rgb
);
    localparam integer TIMER_BITS = $clog2(BIT_CYCLES);
    localparam integer PIXELS = 160 * 120;

    (* ram_style = "block" *) reg [7:0] frame [0:PIXELS-1];
    (* ASYNC_REG = "TRUE" *) reg [1:0] rx_sync = '1;
    (* ASYNC_REG = "TRUE" *) reg [1:0] request_sync = 0, complete_sync = 0;
    reg request = 0, complete = 0, capturing = 0;
    wire [14:0] camera_row = {8'b0,pixel_y[8:2]};
    wire [14:0] write_addr = (camera_row << 7) + (camera_row << 5) + {7'b0,pixel_x[9:2]};
    wire sampled_pixel = pixel_valid && pixel_x[1:0] == 0 && pixel_y[1:0] == 0;
    wire [7:0] rgb332 = {pixel_rgb[11:9],pixel_rgb[7:5],pixel_rgb[3:2]};

    always @(posedge cam_clk) begin
        request_sync <= {request_sync[0],request};
        if (cam_reset) begin
            complete <= 0;
            capturing <= 0;
        end else if (frame_end) begin
            if (capturing && frame_ok) begin
                capturing <= 0;
                complete <= request_sync[1];
            end else if (complete != request_sync[1]) capturing <= 1;
        end
    end
    always @(posedge cam_clk) begin
        if (!cam_reset && capturing && sampled_pixel) frame[write_addr] <= rgb332;
    end

    typedef enum logic [1:0] {RX_IDLE, RX_START, RX_DATA, RX_STOP} rx_state_t;
    rx_state_t rx_state = RX_IDLE;
    reg [TIMER_BITS-1:0] rx_timer = 0;
    reg [2:0] rx_index = 0;
    reg [7:0] rx_byte = 0;
    reg get_image = 0;
    always @(posedge clk100mhz) begin
        rx_sync <= {rx_sync[0],uart_rx};
        get_image <= 0;
        if (rx_state == RX_IDLE) begin
            if (!rx_sync[1]) begin
                rx_state <= RX_START;
                rx_timer <= TIMER_BITS'(BIT_CYCLES / 2 - 1);
            end
        end else if (rx_timer != 0) rx_timer <= rx_timer - 1'b1;
        else begin
            rx_timer <= TIMER_BITS'(BIT_CYCLES - 1);
            case (rx_state)
                RX_START: begin
                    rx_state <= rx_sync[1] ? RX_IDLE : RX_DATA;
                    rx_index <= 0;
                end
                RX_DATA: begin
                    rx_byte <= {rx_sync[1],rx_byte[7:1]};
                    rx_index <= rx_index + 1'b1;
                    if (rx_index == 7) rx_state <= RX_STOP;
                end
                RX_STOP: begin
                    get_image <= rx_sync[1] && rx_byte == 8'h63;
                    rx_state <= RX_IDLE;
                end
                default: rx_state <= RX_IDLE;
            endcase
        end
    end

    // Reply to ASCII 'c' with four ASCII signature bytes and 19,200 RGB332 bytes.
    reg pending = 0, sending = 0;
    reg [14:0] packet_pos = 0;
    reg [14:0] read_addr = 0;
    reg [7:0] read_rgb;
    reg [9:0] tx_bits = '1;
    reg [3:0] tx_left = 0;
    reg [TIMER_BITS-1:0] tx_timer = 0;
    reg [7:0] next_byte;
    always @* begin
        case (packet_pos)
            0: next_byte = "O";
            1: next_byte = "V";
            2: next_byte = "7";
            3: next_byte = "6";
            default: next_byte = read_rgb;
        endcase
    end
    always @(posedge clk100mhz) read_rgb <= frame[read_addr];

    assign uart_tx = tx_bits[0];
    always @(posedge clk100mhz) begin
        complete_sync <= {complete_sync[0],complete};
        if (!pending && !sending && get_image) begin
            pending <= 1;
            request <= !request;
        end
        if (pending && complete_sync[1] == request) begin
            pending <= 0;
            sending <= 1;
            packet_pos <= 0;
            read_addr <= 0;
        end

        if (tx_left != 0) begin
            if (tx_timer != 0) tx_timer <= tx_timer - 1'b1;
            else begin
                tx_bits <= {1'b1,tx_bits[9:1]};
                tx_left <= tx_left - 1'b1;
                tx_timer <= TIMER_BITS'(BIT_CYCLES - 1);
            end
        end else if (sending) begin
            if (packet_pos == 15'(PIXELS + 4)) sending <= 0;
            else begin
                tx_bits <= {1'b1,next_byte,1'b0};
                tx_left <= 10;
                tx_timer <= TIMER_BITS'(BIT_CYCLES - 1);
                if (packet_pos >= 4 && read_addr < 15'(PIXELS - 1)) read_addr <= read_addr + 1'b1;
                packet_pos <= packet_pos + 1'b1;
            end
        end
    end
endmodule
