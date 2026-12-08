`timescale 1ns / 1ps
`default_nettype none

/*
 * traffic_generator
 *
 * Module to provide the memory interface IP with the signals it needs,
 * decides what commands are issued in what order. Arbitrates between
 * write requests issued by write_axis, and read requests cycling through
 * the 720p frame buffer, whose responses are fed into read_axis.
 *
 * We've provided the state machine that manages the arbitration between
 * these requests, and the connections to each AXI-Stream. Your job is
 * to determine the address needed for each read and write request, likely
 * using some evt_counters!
 */

module traffic_generator(
    input wire           clk,      // should be ui clk of DDR3!
    input wire           rst,

    input wire calib_complete,

    // UberDDR3 Control Signals
    output logic [23:0]  memrequest_addr,
    output logic         memrequest_en,
    output logic [127:0] memrequest_write_data,
    output logic         memrequest_write_enable,
    input wire [127:0]   memrequest_resp_data,
    input wire           memrequest_complete,
    input wire           memrequest_busy,
    // Write AXIS FIFO input
    input wire [127:0]   write_axis_data,
    input wire           write_axis_tlast,
    input wire           write_axis_valid,
    output logic         write_axis_ready,
    // Read AXIS FIFO output
    output logic [127:0] read_axis_data,
    output logic         read_axis_tlast,
    output logic         read_axis_valid,
    input wire           read_axis_af, // almost full signal
    input wire           read_axis_ready
);
    // 1280 × 720 pixels, eight RGB565 pixels per 128-bit burst.
    localparam logic [23:0] LAST_BURST = 24'd115199;

    typedef enum logic [1:0] {
        WAIT_CALIB, LOAD, DRAIN_WRITES, SCAN
    } state_t;

    state_t state;
    logic [23:0] wr_addr, rd_addr;
    logic [3:0] pending_reads;

    wire cmd_full, cmd_empty;
    wire [24:0] completed_cmd;

    wire accepted = memrequest_en && !memrequest_busy;
    wire completed = memrequest_complete && !cmd_empty;
    wire read_done = completed && !completed_cmd[24];
    wire write_done = completed && completed_cmd[24];
    wire read_issue = accepted && !memrequest_write_enable;

    assign write_axis_ready = (state == LOAD) && !cmd_full && !memrequest_busy;

    assign memrequest_addr = (state == LOAD) ? wr_addr : rd_addr;
    assign memrequest_write_data = write_axis_data;
    assign memrequest_write_enable = (state == LOAD);

    assign memrequest_en = !cmd_full && (((state == LOAD) && write_axis_valid) || ((state == SCAN) && !read_axis_af && (pending_reads < 4'd8)));

    assign read_axis_data = memrequest_resp_data;
    assign read_axis_valid = read_done;
    assign read_axis_tlast = (completed_cmd[23:0] == LAST_BURST);

    command_fifo #(.DEPTH(64), .WIDTH(25)) requests (
        .clk(clk),
        .rst(rst),
        .write(accepted),
        .command_in({memrequest_write_enable, memrequest_addr}),
        .full(cmd_full),
        .read(completed),
        .command_out(completed_cmd),
        .empty(cmd_empty)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= WAIT_CALIB;
            wr_addr <= '0;
            rd_addr <= '0;
            pending_reads <= '0;
        end else begin
            case ({read_issue, read_done})
                2'b10: pending_reads <= pending_reads + 1'b1;
                2'b01: pending_reads <= pending_reads - 1'b1;
                default: ;
            endcase

            case (state)
                WAIT_CALIB:
                    if (calib_complete)
                        state <= LOAD;

                LOAD:
                    if (accepted) begin
                        if (write_axis_tlast)
                            state <= DRAIN_WRITES;
                        else
                            wr_addr <= wr_addr + 1'b1;
                    end

                DRAIN_WRITES:
                    if (write_done && completed_cmd[23:0] == LAST_BURST)
                        state <= SCAN;

                SCAN:
                    if (read_issue)
                        rd_addr <= (rd_addr == LAST_BURST)
                                 ? 24'd0 : rd_addr + 1'b1;

                default: state <= WAIT_CALIB;
            endcase
        end
    end
endmodule

`default_nettype wire
