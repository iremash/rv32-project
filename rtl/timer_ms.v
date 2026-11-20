module timer_ms #(
  parameter CLKS_PER_MS = 27000
)(
  input clk, reset,
  output reg [31:0] milliseconds
);
  localparam COUNT_WIDTH = CLKS_PER_MS > 1 ? $clog2(CLKS_PER_MS) : 1;
  reg [COUNT_WIDTH-1:0] prescaler;

  always @(posedge clk) begin
    if (reset) begin
      prescaler <= 0;
      milliseconds <= 0;
    end else if (prescaler == CLKS_PER_MS - 1) begin
      prescaler <= 0;
      milliseconds <= milliseconds + 1'b1;
    end else begin
      prescaler <= prescaler + 1'b1;
    end
  end
endmodule
