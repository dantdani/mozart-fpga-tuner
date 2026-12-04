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
            valid <= 1'b0;
            read_en <= 1'b0;

            case (scoring_state)
                IDLE: begin
                    if (start)begin
                        candidate_bin <= predicted_bin;
                        nth_harmonic <= 1;
                        harmonic_score <= 0;
                        scoring_state <= REQUESTED_POWER;
                    end
                end

                REQUESTED_POWER: begin
                    read_addr <= candidate_bin * nth_harmonic;
                    read_en <= 1;
                    scoring_state <= ADD_POWER;
                end

                ADD_POWER: begin
                    if (read_valid)begin
                        case (nth_harmonic)
                            1:begin
                                harmonic_score <= harmonic_score + power_val;
                            end
                            2:begin
                                harmonic_score <= harmonic_score + (power_val >> 1);
                            end
                            3:begin
                                harmonic_score <= harmonic_score + (power_val / 3);
                            end
                            4:begin
                                harmonic_score <= harmonic_score + (power_val >> 2);
                            end
                            default: begin
                            end
                        endcase

                        if (nth_harmonic == 4)begin
                            valid <= 1;
                            scoring_state<= IDLE;
                        end
                        else begin
                            nth_harmonic <= nth_harmonic + 1;
                            scoring_state <= REQUESTED_POWER;
                        end
                    end
                end

                default: scoring_state <= IDLE;

            endcase

        end

    end

endmodule

`default_nettype wire