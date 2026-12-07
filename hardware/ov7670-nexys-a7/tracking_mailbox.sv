`timescale 1ns/1ps
module tracking_mailbox (
    input wire src_clk, src_valid, src_present,
    input wire [9:0] src_x,
    input wire [8:0] src_y,
    input wire dst_clk,
    output reg dst_valid = 0,
    output reg dst_present = 0,
    output reg [9:0] dst_x = 0,
    output reg [8:0] dst_y = 0
);
    reg [19:0] payload = 0;
    reg request = 0, acknowledge = 0;
    (* ASYNC_REG = "TRUE" *) reg [1:0] ack_sync = 0;
    (* ASYNC_REG = "TRUE" *) reg [2:0] request_sync = 0;
    always @(posedge src_clk) begin
        ack_sync <= {ack_sync[0], acknowledge};
        if (src_valid && request == ack_sync[1]) begin
            payload <= {src_present,src_x,src_y};
            request <= !request;
        end
    end
    // The sender keeps the payload stable until acknowledgement.
    always @(posedge dst_clk) begin
        request_sync <= {request_sync[1:0], request};
        dst_valid <= request_sync[2] != acknowledge;
        if (request_sync[2] != acknowledge) begin
            {dst_present,dst_x,dst_y} <= payload;
            acknowledge <= request_sync[2];
        end
    end
endmodule
