`timescale 1ns / 1ps
`default_nettype none
 
module command_fifo #(parameter DEPTH=16, parameter WIDTH=16)(
        input wire clk,
        input wire rst,
        input wire write,
        input wire [WIDTH-1:0] command_in,
        output logic full,
 
        output logic [WIDTH-1:0] command_out,
        input wire read,
        output logic empty
    );
 
    logic [$clog2(DEPTH):0]   write_pointer;
    logic [$clog2(DEPTH):0]   read_pointer;
    logic [WIDTH-1:0] fifo [DEPTH-1:0]; //when read asynchronously/combinationally, will result in distributed RAM usage

    assign command_out = fifo[read_pointer[$clog2(DEPTH)-1:0]];
 
    //your design here.
    always_ff @(posedge clk) begin
        if (rst) begin
            write_pointer <= 0;
            read_pointer <= 0;
        end else begin
            if (write && !full) begin
                fifo[write_pointer[$clog2(DEPTH)-1:0]] <= command_in;
                write_pointer <= write_pointer + 1;
            end 
            
            if (read && !empty) begin
                read_pointer <= read_pointer + 1;    
            end 
        end
    end

    assign full = (write_pointer[$clog2(DEPTH)] != read_pointer[$clog2(DEPTH)]) && (write_pointer[$clog2(DEPTH)-1:0] == read_pointer[$clog2(DEPTH)-1:0]);
    assign empty = (read_pointer == write_pointer);
 
endmodule
`default_nettype wire