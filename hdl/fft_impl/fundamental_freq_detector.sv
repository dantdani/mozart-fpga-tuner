
`default_nettype none

module fundamental_freq_detector(
    input wire clk,
    input wire rst,
    input wire [31:0] spectrum_power,
    input wire [11:0] spectrum_bin_index,
    input wire spectrum_valid,
    input wire frame_start,
    input wire spectrum_ready,

    output logic [11:0] read_addr,
    output logic read_en,
    output logic [11:0] fundamental_bin_index,
    output logic [31:0] fundamental_strength,
    output logic out_valid,
    output logic [15:0] confidence_out
    );

    // need to determine the first bin to do the freq detection to avoid searching very low frequencies
    localparam logic [11:0] FIRST_SEARCH_BIN = 7;
    localparam logic [11:0] LAST_SEARCH_BIN = 85;


    logic [11:0] curr_candidate_bin;
    logic [33:0] max_score_so_far;

    typedef enum logic [1:0] {
        IDLE,
        REQUEST_SCORE,
        WAITING_FOR_SCORE
    } state_t;

    state_t freq_detector_state;

    logic scoring_start;
    logic [33:0] harmonic_score;
    logic score_valid;

    harmonic_scoring harmonic_score_inst (
        .clk(clk),
        .rst(rst),
        .start(scoring_start),
        .predicted_bin(curr_candidate_bin),

        .power_val(spectrum_power),
        .read_valid(spectrum_valid),

        .read_addr(read_addr),
        .read_en(read_en),

        .harmonic_score(harmonic_score),
        .valid(score_valid)
    );

    always_ff @(posedge clk)begin
        if (rst)begin
            fundamental_bin_index <= 0;
            fundamental_strength <= 0;
            out_valid <= 0;
            confidence_out <= 0;

            freq_detector_state <= IDLE;
            curr_candidate_bin <= FIRST_SEARCH_BIN;
            max_score_so_far <= 0;

            scoring_start <= 0;
        end
        else begin
            out_valid <= 0;
            scoring_start <= 0;
            case (freq_detector_state)
                IDLE: begin
                    // we wait until we hav a complete fft spectrum
                    if (spectrum_ready)begin
                        curr_candidate_bin <= FIRST_SEARCH_BIN;
                        max_score_so_far <= 0;
                        fundamental_bin_index <= 0;
                        freq_detector_state <= REQUEST_SCORE;
                    end

                end


                REQUEST_SCORE: begin
                    // harmoni score evaluates curr freq bin
                    scoring_start <= 1;
                    freq_detector_state <= WAITING_FOR_SCORE;

                end

                WAITING_FOR_SCORE: begin
                    if (score_valid)begin
                        if (harmonic_score > max_score_so_far)begin
                            max_score_so_far <= harmonic_score;
                            fundamental_bin_index <= curr_candidate_bin;
                            fundamental_strength <= harmonic_score >> 2;
                        end

                        if (curr_candidate_bin == LAST_SEARCH_BIN)begin
                            out_valid <= 1;
                            freq_detector_state <= IDLE;
                        end
                        
                        else begin
                            curr_candidate_bin <= curr_candidate_bin + 1;
                            freq_detector_state <= REQUEST_SCORE;
                        end
                    end

                end

                default:begin
                    freq_detector_state <= IDLE;
                end
            endcase
        end
    end

endmodule

`default_nettype wire
