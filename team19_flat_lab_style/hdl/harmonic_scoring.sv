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

    typedef enum logic [2:0] {
        IDLE,
        REQUESTED_POWER,
        WAIT_POWER, 
        WEIGHT_POWER,
        ADD_POWER
    } state_t;

    logic [31:0] power_q, weighted_power;
    wire [39:0] third_scaled = {8'b0, power_q} * 40'd85;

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
            power_q <= '0;
            weighted_power <= '0;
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
                    scoring_state <= WAIT_POWER;
                end

                WAIT_POWER: begin
                    if (read_valid) begin
                        power_q <= power_val;
                        scoring_state <= WEIGHT_POWER;
                    end
                end

                WEIGHT_POWER: begin
                    case (nth_harmonic)
                        3'd1: weighted_power <= power_q;
                        3'd2: weighted_power <= power_q >> 1;
                        3'd3: weighted_power <= third_scaled[39:8];
                        3'd4: weighted_power <= power_q >> 2;
                        default: weighted_power <= '0;
                    endcase
                    scoring_state <= ADD_POWER;
                end

                ADD_POWER: begin
                    harmonic_score <= harmonic_score + {2'b0, weighted_power};

                    if (nth_harmonic == 3'd4) begin
                        valid <= 1'b1;
                        scoring_state <= IDLE;
                    end else begin
                        nth_harmonic <= nth_harmonic + 1'b1;
                        scoring_state <= REQUESTED_POWER;
                    end
                end

                default: scoring_state <= IDLE;

            endcase

        end

    end

endmodule

`default_nettype wire