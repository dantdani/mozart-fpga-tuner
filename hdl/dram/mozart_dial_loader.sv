`default_nettype none

module mozart_dial_loader #(
    parameter MEM_FILE = "mozart_dial.mem",
    parameter integer RUN_COUNT = 9518
)(
    input wire clk, rst, ready,
    output wire valid,
    output logic [10:0] x,
    output logic [9:0] y,
    output wire [15:0] pixel
);
    localparam integer ADDR_W = (RUN_COUNT < 2) ? 1 : $clog2(RUN_COUNT);

    typedef enum logic [1:0] {
        FETCH, 
        STREAM,
        DONE} state_t;
    state_t state;
    logic [31:0] rom [0:RUN_COUNT-1];

    // initialize ROM with compressed background pixel data.
    // reference: https://fpga.mit.edu/6205/_static/F26/documentation/1800-2017.pdf
    initial begin
        $readmemh(MEM_FILE, rom);
    end

    logic [ADDR_W-1:0] addr;
    logic [31:0] word_q;
    logic [15:0] run_index;

    always_ff @(posedge clk)
        if (!rst && state == FETCH) begin
            word_q <= rom[addr];
        end

    assign valid = !rst && (state == STREAM);
    assign pixel = word_q[15:0];

    always_ff @(posedge clk) begin
        if (rst) begin
            state <= FETCH;
            addr <= '0;
            run_index <= '0;
            x <= '0;
            y <= '0;
        end else begin
            case (state)
                FETCH: state <= STREAM;
                STREAM: if (ready) begin
                    if (x == 11'd1279 && y == 10'd719) begin
                        state <= DONE;
                    end else begin
                        if (x == 11'd1279) begin
                            x <= '0;
                            y <= y + 1'b1;
                        end else begin
                            x <= x + 1'b1;
                        end
                        if (run_index == word_q[31:16]) begin
                            run_index <= '0;
                            addr <= addr + 1'b1;
                            state <= FETCH;
                        end else begin
                            run_index <= run_index + 1'b1;
                        end
                    end
                end
                DONE: ;
                default: state <= FETCH;
            endcase
        end
    end
endmodule

`default_nettype wire
