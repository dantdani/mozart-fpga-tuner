`default_nettype none

module sweep_control (
    input wire clk,
    input wire rst,
    input wire new_frame,

    output logic signed [31:0] sweep_angle,
    output logic signed [31:0] cordic_angle,
    output logic result_to_be_negated,
    output logic begin_cordic
    );

    // this module controls the rotation angle of the needle
    // every frame, we increase the angle by 1 degree in the range [0, 359] and reset
    // to avoid the limitations of cordic angles, we convert larger angles into the range it supports
    
    localparam logic signed [31:0] ONE_DEGREE = 65536; // 1deg
    localparam logic signed [31:0] MAX_ANGLE = 23527424; // 359deg
    localparam logic signed [31:0] NINETY= 90 * ONE_DEGREE;
    localparam logic signed [31:0] ONE_EIGHTY = 180 * ONE_DEGREE;
    localparam logic signed [31:0] TWO_SEVENTY = 270 * ONE_DEGREE;
    localparam logic signed [31:0] THREE_SIXTY = 360 * ONE_DEGREE;



    always_comb begin
        if (sweep_angle <= NINETY)begin
            // [0, 90]
            cordic_angle = sweep_angle;
            result_to_be_negated = 0;

        end
        else if (sweep_angle <= TWO_SEVENTY)begin
            // [91, 270]
            cordic_angle = sweep_angle - ONE_EIGHTY;
            result_to_be_negated = 1;
        end
        else begin
            // [271, 359]
            cordic_angle = sweep_angle - THREE_SIXTY;
            result_to_be_negated = 0;
        end
    end


    always_ff @(posedge clk)begin
        if (rst)begin
            sweep_angle <= 0;
            begin_cordic <= 0;
        end
        else begin
            begin_cordic <= new_frame;

            if (new_frame)begin
                if (sweep_angle == MAX_ANGLE)begin
                    // reset back to 0
                    sweep_angle <= 0;
                end
                
                else begin
                    // shift by one 
                    sweep_angle <= sweep_angle + ONE_DEGREE;
                end
            end
        end
    end


endmodule;

`default_nettype wire