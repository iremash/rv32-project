`timescale 1ns/1ps
module tb_top;
  reg clk = 0;
  wire tx, pwm, buzzer;
  wire [5:0] led_n;
  reg [9:0] expected_frame = {1'b1, 8'h4f, 1'b0};
  integer bit_index;

  top dut(
    .clk_27m(clk), .uart_rx_pin(1'b1), .buttons_n(2'b11),
    .uart_tx_pin(tx), .pwm_pin(pwm), .buzzer(buzzer), .led_n(led_n)
  );

  always #5 clk = !clk;

  initial begin
    repeat (15) begin
      @(negedge clk);
      if (dut.reset !== 1'b1 || dut.system.core.pc !== 0 || tx !== 1'b1 ||
          led_n !== 6'h3f || pwm !== 1'b0 || buzzer !== 1'b0)
        $fatal(1, "Unexpected pin or CPU state during startup reset");
    end
    @(negedge clk);
    if (dut.reset !== 1'b0 || dut.system.core.pc !== 0)
      $fatal(1, "Startup reset did not release after 16 clocks");
    @(negedge tx);
    if (led_n !== 6'h3e || buzzer !== 1'b0)
      $fatal(1, "Board firmware did not configure the outputs");
    repeat (117) @(negedge clk);
    for (bit_index = 0; bit_index < 10; bit_index = bit_index + 1) begin
      if (tx !== expected_frame[bit_index])
        $fatal(1, "Board firmware UART frame mismatched at bit %0d", bit_index);
      if (bit_index != 9)
        repeat (234) @(negedge clk);
    end
    $display("PASS board startup");
    $finish;
  end

  initial begin
    #40000;
    $fatal(1, "Board startup timeout");
  end
endmodule
