module top #(
  parameter PROGRAM = "build/board.hex",
  parameter PROGRAM_ADDR_BITS = 8,
  parameter MIC_ENABLE = 0,
  parameter MIC_RIGHT = 0
)(
  input clk_27m, uart_rx_pin, mic_data,
  input [1:0] buttons_n,
  output uart_tx_pin, pwm_pin, buzzer, mic_clk,
  output [5:0] led_n
);
  // Gowin configuration initializes the counter before the first clock edge.
  reg [4:0] reset_count = 5'd0;
  wire reset = !reset_count[4];

  always @(posedge clk_27m) begin
    if (reset)
      reset_count <= reset_count + 1'b1;
  end

  soc #(.PROGRAM(PROGRAM), .CLK_HZ(27000000), .SYNC_DMEM(1),
        .PROGRAM_ADDR_BITS(PROGRAM_ADDR_BITS), .MIC_ENABLE(MIC_ENABLE), .MIC_RIGHT(MIC_RIGHT)) system(
    .clk(clk_27m), .reset(reset), .uart_rx_pin(uart_rx_pin), .buttons_n(buttons_n),
    .mic_data(mic_data), .mic_clk(mic_clk), .uart_tx_pin(uart_tx_pin), .pwm_pin(pwm_pin), .buzzer(buzzer), .led_n(led_n)
  );
endmodule
