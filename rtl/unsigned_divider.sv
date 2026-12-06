`timescale 1ns/1ps

module unsigned_divider #(
    parameter int WIDTH = 26
) (
    input  logic             clk,
    input  logic             rst,
    input  logic             start,
    input  logic [WIDTH-1:0] numerator,
    input  logic [WIDTH-1:0] denominator,
    output logic             busy,
    output logic             done,
    output logic [WIDTH-1:0] quotient
);
    localparam int STEPS_BITS = $clog2(WIDTH + 1);

    logic [WIDTH-1:0] divisor;
    logic [WIDTH-1:0] remainder;
    logic [STEPS_BITS-1:0] steps_left;
    logic [WIDTH:0] shifted_remainder;
    logic [WIDTH:0] reduced_remainder;
    logic quotient_bit;

    // One restoring-division step per clock. The quotient register starts
    // with the numerator and is filled from its least significant end.
    assign shifted_remainder = {remainder, quotient[WIDTH-1]};
    assign quotient_bit = shifted_remainder >= {1'b0, divisor};
    assign reduced_remainder = quotient_bit
                             ? shifted_remainder - {1'b0, divisor}
                             : shifted_remainder;

    always_ff @(posedge clk) begin
        if (rst) begin
            busy       <= 1'b0;
            done       <= 1'b0;
            quotient   <= '0;
            divisor    <= '0;
            remainder  <= '0;
            steps_left <= '0;
        end else begin
            done <= 1'b0;
            if (busy) begin
                quotient   <= {quotient[WIDTH-2:0], quotient_bit};
                remainder  <= reduced_remainder[WIDTH-1:0];
                steps_left <= steps_left - 1'b1;
                if (steps_left == 1) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end
            end else if (start) begin
                if (denominator == '0) begin
                    quotient <= '0;
                    done     <= 1'b1;
                end else begin
                    quotient   <= numerator;
                    divisor    <= denominator;
                    remainder  <= '0;
                    steps_left <= STEPS_BITS'(WIDTH);
                    busy       <= 1'b1;
                end
            end
        end
    end
endmodule
