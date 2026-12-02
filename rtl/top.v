module top #(
  parameter PROGRAM = "build/board.hex"
)(
  input clk_27m, uart_rx_pin,
  input [1:0] buttons_n,
  output uart_tx_pin, pwm_pin, buzzer,
  output [5:0] led_n
);
  // Gowin configuration initializes the counter before the first clock edge.
  reg [4:0] reset_count = 5'd0;
  wire reset = !reset_count[4];

  always @(posedge clk_27m) begin
    if (reset)
      reset_count <= reset_count + 1'b1;
  end

  soc #(.PROGRAM(PROGRAM), .CLK_HZ(27000000), .SYNC_DMEM(1)) system(
    .clk(clk_27m), .reset(reset), .uart_rx_pin(uart_rx_pin), .buttons_n(buttons_n),
    .uart_tx_pin(uart_tx_pin), .pwm_pin(pwm_pin), .buzzer(buzzer), .led_n(led_n)
  );
endmodule
