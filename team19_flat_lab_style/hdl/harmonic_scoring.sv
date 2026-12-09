`default_nettype none

module harmonic_scoring(
    input wire clk,
    input wire rst,
    input wire start,
    input wire [11:0] predicted_bin, // candidate fundamental freq bin

    input wire [31:0] power_val,
    input wire read_valid,

    output logic [11:0] read_addr,
    output logic read_en,

    output logic [33:0] harmonic_score,
    output logic valid
    );

    logic [3:0] nth_harmonic;

    typedef enum logic [2:0] {
        IDLE,
        SETUP_HARMONIC,
        REQUESTED_POWER,
        WAIT_POWER,
        ADD_POWER
    } state_t;

    state_t scoring_state;

    logic [11:0] candidate_bin;

    // A fractional-bin fundamental puts its k-th harmonic up to k/2 bins away
    // from k*bin, so each harmonic is read as a window and the max is kept.
    // Eight harmonics so a candidate's set covers the 2f candidate's first four:
    // a bright attack can no longer score the octave above the fundamental.
    localparam logic [3:0] NUM_HARMONICS = 4'd8;
    logic signed [3:0] win_offset, win_radius;
    logic [31:0] harmonic_max;

    always_comb begin
        case (nth_harmonic)
            4'd1:       win_radius = 4'sd0;
            4'd2, 4'd3: win_radius = 4'sd1;
            4'd4, 4'd5: win_radius = 4'sd2;
            4'd6, 4'd7: win_radius = 4'sd3;
            default:    win_radius = 4'sd4;
        endcase
    end

    always_ff @(posedge clk)begin
        if (rst)begin
            valid <= 0;
            read_en <= 0;
            read_addr <= 0;
            harmonic_score <= 0;
            nth_harmonic <= 0;
            candidate_bin <= 0;
            scoring_state <= IDLE;
            win_offset <= '0;
            harmonic_max <= '0;
        end
        else begin
            valid <= 1'b0;
            read_en <= 1'b0;

            case (scoring_state)
                IDLE: begin
                    if (start)begin
                        candidate_bin <= predicted_bin;
                        nth_harmonic <= 1;
                        harmonic_score <= 0;
                        scoring_state <= SETUP_HARMONIC;
                    end
                end

                SETUP_HARMONIC: begin
                    win_offset <= -win_radius;
                    harmonic_max <= '0;
                    scoring_state <= REQUESTED_POWER;
                end

                REQUESTED_POWER: begin
                    read_addr <= 12'(candidate_bin * nth_harmonic) + 12'(win_offset);
                    read_en <= 1;
                    scoring_state <= WAIT_POWER;
                end

                WAIT_POWER: begin
                    if (read_valid) begin
                        if (power_val > harmonic_max)
                            harmonic_max <= power_val;

                        if (win_offset == win_radius) begin
                            scoring_state <= ADD_POWER;
                        end else begin
                            win_offset <= win_offset + 1'b1;
                            scoring_state <= REQUESTED_POWER;
                        end
                    end
                end

                ADD_POWER: begin
                    harmonic_score <= harmonic_score + {2'b0, harmonic_max};

                    if (nth_harmonic == NUM_HARMONICS) begin
                        valid <= 1'b1;
                        scoring_state <= IDLE;
                    end else begin
                        nth_harmonic <= nth_harmonic + 1'b1;
                        scoring_state <= SETUP_HARMONIC;
                    end
                end

                default: scoring_state <= IDLE;

            endcase

        end

    end

endmodule

`default_nettype wire
