module uart_rx #(
  parameter CLKS_PER_BIT = 234
)(
  input clk, reset, rx, consume,
  output reg [7:0] data,
  output reg ready
);
  localparam COUNT_WIDTH = CLKS_PER_BIT > 1 ? $clog2(CLKS_PER_BIT) : 1;
  localparam HALF_BIT = CLKS_PER_BIT > 1 ? CLKS_PER_BIT / 2 : 1;
  localparam [3:0] START = 0, STOP = 9, WAIT_HIGH = 10;

  (* ASYNC_REG = "TRUE" *) reg rx_meta, rx_sync;
  reg [COUNT_WIDTH-1:0] clocks_left;
  reg [3:0] bit_index;
  reg [7:0] frame;
  reg receiving;

  always @(posedge clk) begin
    if (reset) begin
      rx_meta <= 1'b1;
      rx_sync <= 1'b1;
      clocks_left <= 0;
      bit_index <= START;
      frame <= 0;
      receiving <= 1'b0;
      data <= 0;
      ready <= 1'b0;
    end else begin
      rx_meta <= rx;
      rx_sync <= rx_meta;
      if (consume)
        ready <= 1'b0;

      if (!receiving) begin
        if (!rx_sync) begin
          receiving <= 1'b1;
          clocks_left <= HALF_BIT - 1;
          bit_index <= START;
        end
      end else if (bit_index == WAIT_HIGH) begin
        if (rx_sync)
          receiving <= 1'b0;
      end else if (clocks_left != 0) begin
        clocks_left <= clocks_left - 1'b1;
      end else if (bit_index == START) begin
        if (rx_sync)
          receiving <= 1'b0;
        else begin
          bit_index <= 1;
          clocks_left <= CLKS_PER_BIT - 1;
        end
      end else if (bit_index == STOP) begin
        if (!rx_sync)
          bit_index <= WAIT_HIGH;
        else begin
          receiving <= 1'b0;
          // Keep the older unread byte unless software consumes it this cycle.
          if (!ready || consume) begin
            data <= frame;
            ready <= 1'b1;
          end
        end
      end else begin
        frame <= {rx_sync, frame[7:1]};
        bit_index <= bit_index + 1'b1;
        clocks_left <= CLKS_PER_BIT - 1;
      end
    end
  end
endmodule
