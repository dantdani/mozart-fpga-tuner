`default_nettype none

module i2s_slot_ctrl #(
    parameter int CLK_FREQ_HZ    = 100_000_000,
    parameter int SAMPLE_RATE_HZ = 48_000,
    parameter bit MIC_CHANNEL    = 1'b0
)(
    input  wire logic clk,
    input  wire logic rst_n,

    output      logic sck,
    output      logic ws,
    output      logic capture_en
);

    localparam int BITS_PER_SLOT  = 32;
    localparam int BCLK_FREQ_HZ   = SAMPLE_RATE_HZ * 64;
    localparam int EDGE_FREQ_HZ   = 2 * BCLK_FREQ_HZ;

    // ============================================================
    // FSM States
    // ============================================================

    typedef enum logic [1:0] {
        ST_SYNC,
        ST_DELAY,
        ST_RECEIVE,
        ST_PADDING
    } state_t;

    state_t state;

    // ============================================================
    // Internal Signals
    // ============================================================

    logic [31:0] phase_acc;
    logic edge_tick;
    logic sck_fall_ce;

    logic [5:0] sync_count;
    logic [4:0] rx_bit_count;
    logic [2:0] pad_count;

    // ============================================================
    // Fractional SCK Generation
    // ============================================================

    assign edge_tick =
        (phase_acc >= CLK_FREQ_HZ - EDGE_FREQ_HZ);

    assign sck_fall_ce = edge_tick && sck;

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            phase_acc <= 32'd0;
            sck       <= 1'b0;
        end else begin
            if (edge_tick) begin
                phase_acc <= phase_acc
                           + EDGE_FREQ_HZ
                           - CLK_FREQ_HZ;

                sck <= ~sck;
            end else begin
                phase_acc <= phase_acc + EDGE_FREQ_HZ;
            end
        end
    end

    // ============================================================
    // Capture Enable
    // ============================================================

    // Capture only during the selected channel's
    // 24 data-bit positions.

    assign capture_en =
        sck_fall_ce &&
        (state == ST_RECEIVE) &&
        (ws == MIC_CHANNEL);

    // ============================================================
    // I2S FSM
    // ============================================================

    always_ff @(posedge clk) begin
        if (!rst_n) begin
            state        <= ST_SYNC;
            ws           <= 1'b0;
            sync_count   <= 6'd0;
            rx_bit_count <= 5'd0;
            pad_count    <= 3'd0;

        end else if (sck_fall_ce) begin

            case (state)

                // --------------------------------------------
                // Initial frame synchronization
                // --------------------------------------------

                ST_SYNC: begin
                    // Ignore one complete 64-bit frame.

                    if (sync_count == 6'd31)
                        ws <= 1'b1;

                    if (sync_count == 6'd63) begin
                        sync_count <= 6'd0;
                        ws         <= 1'b0;
                        state      <= ST_DELAY;
                    end else begin
                        sync_count <= sync_count + 1'b1;
                    end
                end

                // --------------------------------------------
                // I2S one-bit delay
                // --------------------------------------------

                ST_DELAY: begin
                    rx_bit_count <= 5'd0;
                    state        <= ST_RECEIVE;
                end

                // --------------------------------------------
                // Receive 24 serial bit positions
                // --------------------------------------------

                ST_RECEIVE: begin
                    if (rx_bit_count == 5'd23) begin
                        rx_bit_count <= 5'd0;
                        pad_count    <= 3'd0;
                        state        <= ST_PADDING;
                    end else begin
                        rx_bit_count <= rx_bit_count + 1'b1;
                    end
                end

                // --------------------------------------------
                // Remaining 7 bit positions
                // --------------------------------------------

                ST_PADDING: begin
                    if (pad_count == 3'd6) begin
                        pad_count <= 3'd0;
                        ws        <= ~ws;
                        state     <= ST_DELAY;
                    end else begin
                        pad_count <= pad_count + 1'b1;
                    end
                end

                default: begin
                    state <= ST_SYNC;
                end

            endcase
        end
    end

endmodule

`default_nettype wire