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

    logic [2:0] nth_harmonic;

    typedef enum logic [1:0] {
        IDLE,
        REQUESTED_POWER,
        ADD_POWER
    } state_t;


    state_t scoring_state;

    logic [11:0] candidate_bin;

    always_ff @(posedge clk)begin
        if (rst)begin
            valid <= 0;
            read_en <= 0;
            read_addr <= 0;
            harmonic_score <= 0;
            nth_harmonic <= 0;
            candidate_bin <= 0;
            scoring_state <= IDLE;
        end
        else begin
            case (scoring_state)
                IDLE: begin
                    // TODO
                end

                REQUESTED_POWER: begin
                    // TODO

                end

                ADD_POWER: begin
                    // TODO

                end

                default: scoring_state <= IDLE;

            endcase

        end

    end

endmodule

`default_nettype wire