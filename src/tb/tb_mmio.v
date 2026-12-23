`timescale 1ns/1ps
module tb_mmio;
  localparam BIT_CLOCKS = 234, MS_CLOCKS = 27000, BUTTON_CLOCKS = 15 * MS_CLOCKS;
  localparam PWM_PERIOD = 256 * 64;
  localparam [8*17-1:0] COMMANDS = "ALARM 07:30\nSTOP\n";

  reg clk = 0, reset = 1, rx = 1;
  reg [1:0] buttons_n = 2'b11;
  wire tx, pwm, buzzer;
  wire [5:0] led_n;
  integer rx_reads = 0;
  reg reached_led_on = 0, reached_buzzer_on = 0;
  integer i;

  soc #(.PROGRAM("build/mmio.hex"), .SYNC_DMEM(1)) dut(
    .clk(clk), .reset(reset), .uart_rx_pin(rx), .buttons_n(buttons_n),
    .uart_tx_pin(tx), .pwm_pin(pwm), .buzzer(buzzer), .led_n(led_n)
  );

  always #5 clk = !clk;

  always @(negedge clk) begin
    if (led_n == 6'b111110)
      reached_led_on = 1;
    if (buzzer)
      reached_buzzer_on = 1;
  end

  always @(posedge clk) begin
    if (dut.mmio_read && dut.addr == 32'h10000008) begin
      if (!dut.rx_ready)
        $fatal(1, "CPU read RX without a ready byte");
      rx_reads = rx_reads + 1;
      #1;
      if (dut.rx_ready)
        $fatal(1, "Reading UART_RX did not clear ready");
    end
  end

  task expect_tx(input [7:0] expected);
    reg [9:0] frame;
    integer bit_no, cycle;
    begin
      frame = {1'b1, expected, 1'b0};
      @(posedge dut.tx_busy);
      for (bit_no = 0; bit_no < 10; bit_no = bit_no + 1) begin
        for (cycle = 0; cycle < BIT_CLOCKS; cycle = cycle + 1) begin
          @(negedge clk);
          if (tx !== frame[bit_no] || dut.tx_busy !== 1'b1)
            $fatal(1, "TX byte %h bit %0d cycle %0d", expected, bit_no, cycle);
        end
      end
      @(negedge clk);
      if (dut.tx_busy !== 1'b0 || tx !== 1'b1)
        $fatal(1, "TX did not return to idle after ten bits");
    end
  endtask

  task drive_rx(input [7:0] data, input good_stop);
    reg [9:0] frame;
    integer bit_no;
    begin
      frame = {good_stop, data, 1'b0};
      for (bit_no = 0; bit_no < 10; bit_no = bit_no + 1) begin
        rx = frame[bit_no];
        repeat (BIT_CLOCKS) @(negedge clk);
      end
      rx = 1;
    end
  endtask

  task expect_pwm(input integer high_clocks);
    integer cycle;
    begin
      @(negedge pwm);
      @(posedge pwm);
      for (cycle = 0; cycle < PWM_PERIOD; cycle = cycle + 1) begin
        @(negedge clk);
        if (pwm !== (cycle < high_clocks))
          $fatal(1, "PWM cycle %0d for high time %0d", cycle, high_clocks);
      end
      @(negedge clk);
      if (pwm !== 1'b1)
        $fatal(1, "PWM did not restart after one period");
    end
  endtask

  initial begin
    repeat (2) @(negedge clk);
    if (tx !== 1'b1 || led_n !== 6'h3f || buzzer !== 1'b0 || pwm !== 1'b0)
      $fatal(1, "Incorrect reset pin levels");
    reset = 0;
    fork
      begin
        expect_tx("O");
        expect_tx("K");
        expect_tx(8'd10);
      end
      begin
        repeat (MS_CLOCKS - 1) @(negedge clk);
        if (dut.milliseconds !== 0)
          $fatal(1, "Timer advanced before 27000 clocks");
        @(negedge clk);
        if (dut.milliseconds !== 1)
          $fatal(1, "Timer did not advance at 27000 clocks");
      end
      begin
        // At 25%, the second pulse ends before the program changes duty at 1 ms.
        @(negedge pwm);
        @(posedge pwm);
        repeat (64 * 64) begin
          @(negedge clk);
          if (pwm !== 1'b1)
            $fatal(1, "25%% PWM high pulse was too short");
        end
        @(negedge clk);
        if (pwm !== 1'b0)
          $fatal(1, "25%% PWM high pulse was too long");
        wait (dut.duty == 192);
        expect_pwm(192 * 64);
      end
      begin
        // Reject a short start glitch and a complete frame with a bad stop bit.
        wait (dut.duty == 192);
        @(negedge clk);
        rx = 0;
        repeat (BIT_CLOCKS / 4) @(negedge clk);
        rx = 1;
        repeat (BIT_CLOCKS) @(negedge clk);
        drive_rx(8'ha5, 1'b0);
        repeat (BIT_CLOCKS) @(negedge clk);
        if (rx_reads != 0 || dut.rx_ready)
          $fatal(1, "UART accepted a glitch or bad stop bit");
        for (i = 16; i >= 0; i = i - 1)
          drive_rx(COMMANDS[i * 8 +: 8], 1'b1);

        buttons_n[1] = 0;
        repeat (BUTTON_CLOCKS / 2) @(negedge clk);
        buttons_n[1] = 1;
        repeat (5) @(negedge clk);
        if (dut.pressed !== 2'b00)
          $fatal(1, "Button bounce escaped the filter");
        buttons_n[0] = 0;
        repeat (BUTTON_CLOCKS + 1) @(negedge clk);
        if (dut.pressed !== 2'b00)
          $fatal(1, "Button accepted before 15 ms plus synchronization");
        @(negedge clk);
        if (dut.pressed !== 2'b01)
          $fatal(1, "Stable button press was not accepted");
        repeat (10) @(negedge clk);
        buttons_n[0] = 1;
        repeat (BUTTON_CLOCKS + 2) @(negedge clk);
        if (dut.pressed !== 2'b00)
          $fatal(1, "Stable button release was not accepted");
      end
    join

    wait (dut.core.trapped);
    if (dut.core.trap_cause !== 4'd3 || !reached_led_on || led_n !== 6'h3f ||
        !reached_buzzer_on || buzzer !== 1'b0 || rx_reads != 17)
      $fatal(1, "MMIO program did not complete successfully");
    for (i = 0; i < 17; i = i + 1) begin
      if (dut.core.data_memory.mem[1 + i / 4][8 * (i % 4) +: 8] !==
          COMMANDS[8 * (16 - i) +: 8])
        $fatal(1, "RX byte %0d did not reach RAM", i);
    end
    $display("PASS MMIO");
    $finish;
  end

  initial begin
    #(15 * 1000000);
    $fatal(1, "MMIO timeout at PC %h", dut.core.pc);
  end
endmodule
