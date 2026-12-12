`timescale 1ns/1ps

// Single-clock FIFO with ready/valid handshakes and no empty bypass.
// WIDTH and DEPTH must both be positive integers.
module sync_fifo #(
    parameter integer WIDTH = 8,
    parameter integer DEPTH = 8
)(
    input  wire             clk,
    input  wire             rst,
    input  wire             in_valid,
    output wire             in_ready,
    input  wire [WIDTH-1:0] in_data,
    output wire             out_valid,
    input  wire             out_ready,
    output wire [WIDTH-1:0] out_data
);
    localparam integer PTR_BITS = (DEPTH > 1) ? $clog2(DEPTH) : 1;
    localparam integer COUNT_BITS = $clog2(DEPTH + 1);
    localparam [PTR_BITS-1:0] LAST_ADDR = DEPTH - 1;
    localparam [COUNT_BITS-1:0] CAPACITY = DEPTH;

    reg [WIDTH-1:0] mem [0:DEPTH-1];
    reg [PTR_BITS-1:0] rd_ptr, wr_ptr;
    reg [COUNT_BITS-1:0] count;

    // The head is visible before the edge; no word is read when empty.
    assign out_valid = !rst && (count != 0);
    assign out_data  = out_valid ? mem[rd_ptr] : {WIDTH{1'b0}};
    wire pop = out_valid && out_ready;

    // A pop on this edge frees space for a simultaneous push, even at full.
    assign in_ready = !rst && ((count != CAPACITY) || pop);
    wire push = in_valid && in_ready;

    function [PTR_BITS-1:0] advance;
        input [PTR_BITS-1:0] ptr;
        begin
            // Explicit wrap also handles non-power-of-two depth and depth 1.
            advance = (ptr == LAST_ADDR) ? {PTR_BITS{1'b0}} : ptr + 1'b1;
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            rd_ptr <= 0;
            wr_ptr <= 0;
            count  <= 0;
        end else begin
            if (push) begin
                mem[wr_ptr] <= in_data;
                wr_ptr      <= advance(wr_ptr);
            end
            if (pop)
                rd_ptr <= advance(rd_ptr);

            case ({push, pop})
                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                default: ; // Both or neither: occupancy is unchanged.
            endcase
        end
    end
endmodule
