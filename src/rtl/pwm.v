module pwm #(
  parameter PRESCALE = 64
)(
  input clk, reset,
  input [7:0] duty,
  output pin
);
  localparam COUNT_WIDTH = PRESCALE > 1 ? $clog2(PRESCALE) : 1;
  reg [COUNT_WIDTH-1:0] prescaler;
  reg [7:0] phase;

  assign pin = phase < duty;

  always @(posedge clk) begin
    if (reset) begin
      prescaler <= 0;
      phase <= 0;
    end else if (prescaler == PRESCALE - 1) begin
      prescaler <= 0;
      phase <= phase + 1'b1;
    end else begin
      prescaler <= prescaler + 1'b1;
    end
  end
endmodule
