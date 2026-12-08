`default_nettype none

// wrapper module to connect the sweep_contorl and conrdic_sincos modules
module sweep_cordic(
    input wire clk,
    input wire rst,
    input wire new_frame,

    output logic signed [31:0] corrected_cosine,
    output logic signed [31:0] corrected_sine,
    output logic out_valid
    );

    logic signed [31:0] cordic_angle;
    logic signed [31:0] cordic_cosine;
    logic signed [31:0] cordic_sine;

    logic result_to_be_negated;
    logic saved_negate;
    logic begin_cordic;
    logic cordic_valid;
    logic cordic_busy;


    sweep_control sweep_inst (
    .clk(clk),
    .rst(rst),
    .new_frame(new_frame),
    .sweep_angle(),
    .cordic_angle(cordic_angle),
    .result_to_be_negated(result_to_be_negated),
    .begin_cordic(begin_cordic)
    );

    cordic_sincos cordic_inst (
        .clk(clk),
        .rst(rst),
        .begin_cordic(begin_cordic),
        .input_angle(cordic_angle),
        .output_cosine(cordic_cosine),
        .output_sine(cordic_sine),
        .out_valid(cordic_valid),
        .busy(cordic_busy)
    );

    always_ff @(posedge clk) begin
        if (rst) begin
            saved_negate <= 0;
        end
        else if (begin_cordic && !cordic_busy) begin
            saved_negate <= result_to_be_negated;
        end
    end

    // correct results
    assign corrected_cosine = saved_negate ? -cordic_cosine : cordic_cosine;
    assign corrected_sine   = saved_negate ? -cordic_sine   : cordic_sine;

    assign out_valid = cordic_valid;

endmodule

`default_nettype wire