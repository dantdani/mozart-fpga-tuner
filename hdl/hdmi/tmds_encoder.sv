`timescale 1ns / 1ps
`default_nettype none
 
module tmds_encoder(
        input wire clk,
        input wire rst,
        input wire [7:0] video_data,  // video data (red, green or blue)
        input wire [1:0] control,   //for blue set to {vs,hs}, else will be 0
        input wire video_enable,    //choose between control (0) or video (1)
        output logic [9:0] tmds
    );
    logic [8:0] q_m;
    logic [7:0] d_copy;
    logic [4:0] tally;
    logic [7:0] one_cnt;
    logic csb;
 
    tm_choice mtm(
        .d(video_data),
        .q_m(q_m)
    );
 
  //your code here.
  always_comb begin
    d_copy = q_m;
    one_cnt = 0;

    for (int i = 0; i < 8; i++) begin
      csb = d_copy & 1;
      d_copy >>= 1;

      if (csb) begin
        one_cnt = one_cnt + 1;
      end
    end
  end

  always_ff @(posedge clk) begin
    if (rst) begin
        tally <= '0;
        tmds <= '0;
    end else begin 
        if (!video_enable) begin
            tally <= '0;
            
            case (control)
             2'b00: begin
                tmds <= 10'b1101010100;
             end

             2'b01: begin
                tmds <= 10'b0010101011;
             end
             
             2'b10: begin
                tmds <= 10'b0101010100;
             end
             
             2'b11: begin
                tmds <= 10'b1010101011;
             end
            endcase
        end else begin
            if (tally == 0 || one_cnt == 4) begin
                tmds[9] <= ~q_m[8];
                tmds[8] <= q_m[8];
                tmds[7:0] <= (q_m[8])? q_m[7:0]: ~q_m[7:0];
                if (q_m[8]==0) begin
                    tally <= tally + (8 - 2*one_cnt);
                end else begin
                    tally <= tally + (2*one_cnt - 8);
                end
            end else begin
                if ((!tally[4] && tally != 0 && one_cnt > 4) || (tally[4] && one_cnt < 4)) begin
                    tmds[9] <= 1;
                    tmds[8] <= q_m[8];
                    tmds[7:0] <= ~q_m[7:0];
                    tally <= tally + 2*q_m[8] + (8 - 2*one_cnt);
                end else begin
                    tmds[9] <= 0;
                    tmds[8] <= q_m[8];
                    tmds[7:0] <= q_m[7:0];
                    tally <= tally - 2*(!q_m[8]) + (2*one_cnt - 8);
                end
            end
        end
    end
  end

 
endmodule
 
`default_nettype wire