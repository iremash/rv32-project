module uart_tx #(
  parameter CLKS_PER_BIT = 234
)(
  input clk, reset, start,
  input [7:0] data,
  output tx,
  output reg busy
);
  localparam COUNT_WIDTH = CLKS_PER_BIT > 1 ? $clog2(CLKS_PER_BIT) : 1;
  reg [COUNT_WIDTH-1:0] clocks_left;
  reg [3:0] bit_index;
  reg [9:0] frame;

  assign tx = busy ? frame[0] : 1'b1;

  always @(posedge clk) begin
    if (reset) begin
      busy <= 1'b0;
      clocks_left <= 0;
      bit_index <= 0;
      frame <= 10'h3ff;
    end else if (!busy) begin
      if (start) begin
        frame <= {1'b1, data, 1'b0};
        busy <= 1'b1;
        clocks_left <= CLKS_PER_BIT - 1;
        bit_index <= 0;
      end
    end else if (clocks_left != 0) begin
      clocks_left <= clocks_left - 1'b1;
    end else if (bit_index == 4'd9) begin
      busy <= 1'b0;
    end else begin
      frame <= {1'b1, frame[9:1]};
      bit_index <= bit_index + 1'b1;
      clocks_left <= CLKS_PER_BIT - 1;
    end
  end
endmodule
