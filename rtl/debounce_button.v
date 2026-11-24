module debounce_button #(
  parameter STABLE_CLKS = 405000
)(
  input clk, reset, pin_n,
  output reg pressed
);
  localparam COUNT_WIDTH = STABLE_CLKS > 1 ? $clog2(STABLE_CLKS) : 1;
  (* ASYNC_REG = "TRUE" *) reg pin_meta, pin_sync;
  reg [COUNT_WIDTH-1:0] count;
  wire sampled_pressed = !pin_sync;

  always @(posedge clk) begin
    if (reset) begin
      pin_meta <= 1'b1;
      pin_sync <= 1'b1;
      pressed <= 1'b0;
      count <= 0;
    end else begin
      pin_meta <= pin_n;
      pin_sync <= pin_meta;
      if (sampled_pressed == pressed)
        count <= 0;
      else if (count == STABLE_CLKS - 1) begin
        pressed <= sampled_pressed;
        count <= 0;
      end else
        count <= count + 1'b1;
    end
  end
endmodule
