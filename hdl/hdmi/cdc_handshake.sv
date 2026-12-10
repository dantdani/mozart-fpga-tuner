`default_nettype none
// keep data_hold stable until the destination acknowledges the request
// retain only the latest update while a transfer is in progress
// both clock domains must be reset together
module cdc_handshake #(parameter integer WIDTH=23)(
    input wire src_clk, src_rst, src_valid,
    input wire [WIDTH-1:0] src_data,
    input wire dst_clk, dst_rst,
    output logic dst_valid,
    output logic [WIDTH-1:0] dst_data
);
    logic request, ack, pending;
    logic [WIDTH-1:0] latest, data_hold;
    logic [1:0] ack_sync, req_sync;

    always_ff @(posedge src_clk) begin
        if (src_rst) begin
            ack_sync <= '0;
            request <= 1'b0;
            pending <= 1'b0;
            latest <= '0;
            data_hold <= '0;
        end else begin
            ack_sync <= {ack_sync[0], ack};
            if (src_valid) begin
                latest <= src_data;
                pending <= 1'b1;
            end
            if ((ack_sync[1] == request) && (src_valid || pending)) begin
                data_hold <= src_valid ? src_data : latest;
                request <= ~request;
                pending <= 1'b0;
            end
        end
    end

    always_ff @(posedge dst_clk) begin
        if (dst_rst) begin
            req_sync <= '0;
            ack <= 1'b0;
            dst_valid <= 1'b0;
            dst_data <= '0;
        end else begin
            req_sync <= {req_sync[0], request};
            dst_valid <= (req_sync[1] != ack);
            if (req_sync[1] != ack) begin
                dst_data <= data_hold;
                ack <= req_sync[1];
            end
        end
    end
endmodule

`default_nettype wire
