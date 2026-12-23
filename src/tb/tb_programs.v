`timescale 1ns/1ps
module tb_programs;
  reg clk = 0, reset = 1;
  reg [31:0] milliseconds = 0;
  wire [5:0] led_n;
  localparam [63:0] HELLO = "Hello\015\012";
  integer sent = 0, step;

  soc #(.PROGRAM("build/blink.hex")) blink(
    .clk(clk), .reset(reset), .uart_rx_pin(1'b1), .buttons_n(2'b11),
    .mic_data(1'b0), .led_n(led_n)
  );
  soc #(.PROGRAM("build/hello.hex"), .CLK_HZ(1152000)) hello(
    .clk(clk), .reset(reset), .uart_rx_pin(1'b1), .buttons_n(2'b11),
    .mic_data(1'b0)
  );
  soc #(.PROGRAM("build/sunrise.hex")) sunrise(
    .clk(clk), .reset(reset), .uart_rx_pin(1'b1), .buttons_n(2'b11),
    .mic_data(1'b0)
  );

  always #5 clk = !clk;
  always @(posedge clk)
    if (hello.mmio_write && hello.addr == 32'h10000000) begin
      if (hello.tx_busy || sent >= 7 || hello.write_data[7:0] !== HELLO[8*(6-sent)+:8])
        $fatal(1, "Hello produced an unexpected UART write");
      sent = sent + 1;
    end

  task expect_led(input [5:0] expected);
    begin
      repeat (50) @(negedge clk);
      if (led_n !== expected)
        $fatal(1, "Blink pin state incorrect at %0d ms", milliseconds);
    end
  endtask

  initial begin
    force blink.milliseconds = milliseconds;
    force sunrise.milliseconds = milliseconds;
    repeat (2) @(negedge clk);
    reset = 0;
    expect_led(6'h3e);
    milliseconds = 999;
    expect_led(6'h3e);
    milliseconds = 1000;
    expect_led(6'h3f);
    milliseconds = 2000;
    expect_led(6'h3e);
    for (step = 1; step <= 15; step = step + 1) begin
      milliseconds = step * 4000;
      repeat (100) @(negedge clk);
      if ((step == 1 && sunrise.duty != 1) ||
          (step == 8 && sunrise.duty != 64) ||
          (step == 15 && sunrise.duty != 255))
        $fatal(1, "Incorrect gamma duty at step %0d", step);
    end
    if (sent != 7)
      $fatal(1, "Hello did not output its full line");
    $display("PASS Blink, Hello and Sunrise");
    $finish;
  end
endmodule
