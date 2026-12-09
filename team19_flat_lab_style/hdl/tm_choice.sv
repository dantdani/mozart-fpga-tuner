module tm_choice (
  input wire [7:0] d,
  output logic [8:0] q_m
  );

  logic [7:0] d_copy;
  logic [7:0] one_cnt;
  logic csb;

  //your code here, friend
  always_comb begin
    d_copy = d;
    one_cnt = 0;  

    for (int i = 0; i < 8; i++) begin
      csb = d_copy & 1;
      d_copy >>= 1;

      if (csb) begin
        one_cnt = one_cnt + 1;
      end
    end

    if (one_cnt > 4 || (one_cnt == 4 && d[0] == 0)) begin
      q_m[0] = d[0];
      for (int i = 1; i < 8; i++) begin
        q_m[i] = ~(q_m[i-1]^d[i]);
      end
      q_m[8] = 0;
    end else begin
      q_m[0] = d[0];
      for (int i = 1; i < 8; i++) begin
        q_m[i] = q_m[i-1]^d[i];
      end
      q_m[8] = 1;
    end
  
  end



endmodule //end tm_choice
