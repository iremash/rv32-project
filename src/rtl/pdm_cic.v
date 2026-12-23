module pdm_cic #(
  parameter RIGHT_CHANNEL = 0
)(
  input clk, reset, pdm_data, consume,
  output pdm_clk,
  output reg signed [19:0] sample,
  output reg ready
);
  reg [3:0] phase;
  reg [5:0] decimation;
  reg signed [19:0] i1, i2, i3, z1, z2, z3;
  wire signed [19:0] c1 = i3 - z1, c2 = c1 - z2, c3 = c2 - z3;

  assign pdm_clk = phase >= 5;

  always @(posedge clk) begin
    if (reset) begin
      phase <= 0;
      decimation <= 0;
      i1 <= 0;
      i2 <= 0;
      i3 <= 0;
      z1 <= 0;
      z2 <= 0;
      z3 <= 0;
      sample <= 0;
      ready <= 0;
    end else begin
      phase <= phase == 9 ? 0 : phase + 1'b1;
      if (consume)
        ready <= 0;
      // Read near the end of the valid half-cycle, before changing CLK.
      if (phase == (RIGHT_CHANNEL ? 9 : 4)) begin
        i1 <= pdm_data ? i1 + 20'sd1 : i1 - 20'sd1;
        i2 <= i2 + i1;
        i3 <= i3 + i2;
        decimation <= decimation + 1'b1;
        if (decimation == 63) begin
          z1 <= i3;
          z2 <= c1;
          z3 <= c2;
          sample <= c3;
          ready <= 1;
        end
      end
    end
  end
endmodule
