`default_nettype none

module cordic_sincos(
    input wire clk,
    input wire rst,
    input wire begin_cordic,
    input wire signed [31:0] input_angle,

    output logic signed [31:0] output_cosine,
    output logic signed [31:0] output_sine,
    output logic out_valid,
    output logic busy
    ); 

    // calculate sine/cosine of an input agnle usign cordic


    // horizontal, vertical, and remaining (angle) componenets
    logic signed [31:0] x_comp;
    logic signed [31:0] y_comp;
    logic signed [31:0] z_comp;

    // we rotate a given vector using a series of smaller rotations - 16 itrs
    // goal: perform one rotation per clock cycle
    logic [3:0] rotation_iters;
    
    // state defs for our cordic 
    typedef enum logic [1:0] {
        IDLE,
        ROTATING,
        DONE
    } state_t;

    state_t cordic_sincos_state;

    // this is the starting X val hich is 0.60725 in Q2.30 
    // this accounts for the increase in vector length during cordic rotations
    localparam logic signed [31:0] INITIAL_X = 652032874;


    // busy logic
    assign busy = (cordic_sincos_state != IDLE);

    // cordic -> use shifts instead of multiplication
    // for iter i, rotation_angle = arctan(2^{-i})

    // rotation angle lookup table
    logic signed [31:0] rotation_angle;
    
    always_comb begin
        case (rotation_iters)
            0: begin
                // arctan(0) = 45 deg 
                rotation_angle = 2949120; 
            end
            1: begin
                // arctan(1/2) = 26.565 deeg
                rotation_angle = 1740967;
            end
            2: begin
                // arctan(1/4) = 14.036 deg
                rotation_angle = 919879;
            end
            3: begin
                // arctan(1/8) = 7.125 deg
                rotation_angle = 466945;
            end
            4: begin
                // arctan(1/16) = 3.576 deg
                rotation_angle = 234379;
            end
            5: begin
                // arctan(1/32) = 1.789911 deg
                rotation_angle = 117304;
            end
            6: begin
                // arctan(1/64) = 0.895174 deg
                rotation_angle = 58667;
            end
            7: begin
                // arctan(1/128) = 0.447614 deg
                rotation_angle = 29335;
            end
            8: begin
                // arctan(1/256) = 0.223811 deg
                rotation_angle = 14668;
            end
            9: begin
                // arctan(1/512) = 0.111906 deg
                rotation_angle = 7334;
            end
            10: begin
                // arctan(1/1024) = 0.055953 deg
                rotation_angle = 3667;
            end
            11: begin
                // arctan(1/2048) = 0.027976 deg
                rotation_angle = 1833;
            end
            12: begin
                // arctan(1/4096) = 0.013988 deg
                rotation_angle = 917;
            end
            13: begin
                // arctan(1/8192) = 0.006994 deg
                rotation_angle = 458;
            end
            14: begin
                // arctan(1/16384) = 0.003497 deg
                rotation_angle = 229;
            end
            15: begin
                // arctan(1/32768) = 0.001749 deg
                rotation_angle = 115;
            end

            default: rotation_angle = 0;

        endcase
    end


    
    always_ff @(posedge clk)begin
        if (rst)begin
            output_cosine <= 0;
            output_sine <= 0;
            out_valid<= 0;

            x_comp <= 0;
            y_comp <= 0;
            z_comp <= 0;
            rotation_iters <= 0;

            cordic_sincos_state <= IDLE;
        end
        else begin
            out_valid <= 0;

            case (cordic_sincos_state)
                IDLE: begin
                    if (begin_cordic)begin
                        x_comp <= INITIAL_X;
                        y_comp <= 0;
                        z_comp <= input_angle; // z_comp hold the remaninig anlge we need to rotate

                        rotation_iters <= 0;
                        cordic_sincos_state <= ROTATING;
                    end
                end

                ROTATING: begin
                    // if we have remaning angle to rotate
                    if (z_comp >= 0)begin
                        x_comp <= x_comp - (y_comp >>> rotation_iters);
                        y_comp <= y_comp + (x_comp >>> rotation_iters);
                        z_comp <= z_comp - rotation_angle;
                    end
                    else begin
                        x_comp <= x_comp + (y_comp >>> rotation_iters);
                        y_comp <= y_comp - (x_comp >>> rotation_iters);
                        z_comp <= z_comp + rotation_angle;
                    end


                    // check if we are done with are small rotations
                    if (rotation_iters == 15)begin
                        cordic_sincos_state <= DONE;
                    end
                    else begin
                        rotation_iters <= rotation_iters + 1;
                    end
                end

                DONE: begin
                    output_cosine <= x_comp;
                    output_sine <= y_comp;
                    out_valid <= 1;
                    cordic_sincos_state <= IDLE;
                end

                default: cordic_sincos_state <= IDLE;

            endcase

        end
    end


endmodule

`default_nettype wire