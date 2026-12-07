`default_nettype none
module evt_counter
    #(
        parameter MAX_COUNT = 16,
        parameter WIDTH = $clog2(MAX_COUNT)
    )
    (   input wire          clk,
        input wire          rst,
        input wire          evt,
        output logic[WIDTH:0]  count
    );
    always_ff @(posedge clk) begin
        if (rst) begin
            count <= 16'b0;
        end else begin
            if (evt) begin
                if (count == MAX_COUNT - 1) begin
                    count <= 0;
                end else begin
                    count <= count + 1'b1;
                end
            end
        end
    end
endmodule
`default_nettype wire