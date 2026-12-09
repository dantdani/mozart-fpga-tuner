`default_nettype none

module note_smoother(
    input wire clk,
    input wire rst,

    input wire [6:0] detected_note_number,
    input wire signed [15:0] detected_cents_off,
    input wire note_valid,
    input wire [15:0] detection_confidence,

    output logic [6:0] stable_note_number,
    output logic signed [15:0] stable_cents_offset,
    output logic stable_note_valid
    );

    logic [6:0] candidate_note;
    logic have_stable_note;
    logic [1:0] matches_so_far;
    logic signed [16:0] cents_sum;
    assign cents_sum = $signed({stable_cents_offset[15], stable_cents_offset}) + $signed({detected_cents_off[15], detected_cents_off});

    localparam min_req_matches_to_decide = 3;

    always_ff @(posedge clk)begin
        if (rst)begin
            stable_note_number <= 0;
            stable_cents_offset <= 0;
            stable_note_valid <= 0;

            candidate_note <= 0;
            matches_so_far <= 0;
            have_stable_note <= 1'b0;
        end
        else begin
            stable_note_valid <= 1'b0;
            if (note_valid)begin
                if (have_stable_note && detected_note_number == stable_note_number) begin
                    matches_so_far <= 0;
                    candidate_note <= detected_note_number;
                    stable_cents_offset <= cents_sum >>> 1;
                    stable_note_valid <= 1'b1;
                end
                else if (detected_note_number == candidate_note)begin
                    if (matches_so_far == min_req_matches_to_decide - 1)begin
                        stable_note_number <= candidate_note;
                        stable_cents_offset <= detected_cents_off;
                        stable_note_valid <= 1;
                        have_stable_note <= 1'b1;
                        matches_so_far <= 0;
                    end
                    else begin
                        matches_so_far <= matches_so_far + 1;
                    end
                end
                else begin
                    candidate_note <= detected_note_number;
                    matches_so_far <= 1;
                end
            end
        end

    end
endmodule

`default_nettype wire
