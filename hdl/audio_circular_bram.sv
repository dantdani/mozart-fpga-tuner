`default_nettype none

module audio_circular_bram #(
    parameter int SAMPLE_WIDTH = 16,
    parameter int BUFFER_DEPTH = 4096,
    parameter int ADDR_WIDTH = $clog2(BUFFER_DEPTH)
)(
    input wire clk,
    input wire rst_n,

    input wire signed [SAMPLE_WIDTH-1:0] sample_in,
    input wire sample_valid,

    input wire rd_en,
    input wire [ADDR_WIDTH-1:0] rd_addr_a,
    input wire [ADDR_WIDTH-1:0] rd_addr_b,

    output wire signed [SAMPLE_WIDTH-1:0] rd_data_a,
    output wire signed [SAMPLE_WIDTH-1:0] rd_data_b,
    output logic rd_valid,
    output wire rd_ready,

    output logic [ADDR_WIDTH-1:0] wr_ptr,
    output logic buffer_full
);

    // Stores 4096 signed 16-bit PCM audio samples.
    // Port A: continuous audio writes.
    // Port B: FFT reads.
    logic [ADDR_WIDTH:0] sample_count;
    
    // wire [SAMPLE_WIDTH-1:0] unused_data;

    // port A write now is only reading
    // to allow to vals being sent out in a cycle we use it to both read and write
    // but it cannot do both at the same time
    // if we have a mic sample, we read it (i.e., prioritize writes)
    // else, we use port A to read with port B
    // goal: process two samples per clock cycle VS. one

    // reason: mic produces a sample every 20.83 microseconds but our fpga runs 
    // ... at 100MHz -> port A just chills most of the time if it only writes

    // we can use port A for reading when we there are no mic samples needed to be written
    // and we are not in reset
    assign rd_ready = !sample_valid && rst_n;

    // signal port A is read to read
    wire do_read;
    assign do_read = rd_en && rd_ready;

    xilinx_true_dual_port_read_first_2_clock_ram #(
        .RAM_WIDTH(SAMPLE_WIDTH),
        .RAM_DEPTH(BUFFER_DEPTH),
        .RAM_PERFORMANCE("LOW_LATENCY"),
        .INIT_FILE("")
    ) audio_bram (
        .addra(sample_valid ? wr_ptr : rd_addr_a),
        .dina(sample_in),
        .clka(clk),
        .wea(sample_valid && rst_n),
        .ena((sample_valid && rst_n) || do_read),
        .rsta(1'b0),
        .regcea(1'b1),
        .douta(rd_data_a),

        .addrb(rd_addr_b),
        .dinb({SAMPLE_WIDTH{1'b0}}),
        .clkb(clk),
        .web(1'b0),
        .enb(do_read),
        .rstb(1'b0),
        .regceb(1'b1),
        .doutb(rd_data_b)
    );

    // Circular write pointer and buffer status
    always_ff @(posedge clk) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            sample_count <= '0;
            buffer_full <= 1'b0;
        end
        else if (sample_valid) begin
            if (wr_ptr == BUFFER_DEPTH - 1)
                wr_ptr <= '0;
            else
                wr_ptr <= wr_ptr + 1'b1;

            if (!buffer_full) begin
                if (sample_count == BUFFER_DEPTH - 1) begin
                    sample_count <= BUFFER_DEPTH;
                    buffer_full <= 1'b1;
                end
                else begin
                    sample_count <= sample_count + 1'b1;
                end
            end
        end
    end

    // Read valid follows the synchronous BRAM read
    always_ff @(posedge clk) begin
        if (!rst_n)
            rd_valid <= 1'b0;
        else
            rd_valid <= do_read;
    end
endmodule

`default_nettype wire
