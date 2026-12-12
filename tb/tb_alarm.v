`timescale 1ns/1ps
module tb_alarm;
  localparam BIT_CLOCKS = 10;
  localparam [8*10-1:0] SET_TIME = "TIME 07:30";
  localparam [8*11-1:0] SET_ALARM = "ALARM 07:30";
  localparam [8*11-1:0] BAD_ALARM = "ALARM 07:99";
  localparam [8*11-1:0] NEXT_ALARM = "ALARM 07:32";
  localparam [8*11-1:0] BUTTON_ALARM = "ALARM 07:35";
  reg clk = 0, reset = 1, rx = 1;
  reg [1:0] buttons_n = 2'b11;
  wire buzzer;
  reg [31:0] milliseconds = 0;
  reg [7:0] output_bytes [0:255];
  integer output_length = 0;
  reg audio_ready = 0;
  reg signed [19:0] audio_sample = 0;
  integer i;

  soc #(.PROGRAM("build/alarm.hex"), .CLK_HZ(1152000),
        .PROGRAM_ADDR_BITS(9), .SYNC_DMEM(1)) dut(
    .clk(clk), .reset(reset), .uart_rx_pin(rx), .buttons_n(buttons_n),
    .mic_data(1'b0), .buzzer(buzzer)
  );

  always #5 clk = !clk;
  always @(posedge clk)
    if (dut.mmio_write && dut.addr == 32'h10000000) begin
      if (dut.tx_busy)
        $fatal(1, "Firmware wrote while UART was busy");
      output_bytes[output_length] = dut.write_data[7:0];
      output_length = output_length + 1;
    end

  task send(input [7:0] value);
    reg [9:0] frame;
    integer bit_no;
    begin
      frame = {1'b1, value, 1'b0};
      for (bit_no = 0; bit_no < 10; bit_no = bit_no + 1) begin
        rx = frame[bit_no];
        repeat (BIT_CLOCKS) @(negedge clk);
      end
    end
  endtask

  task alarm_command(input [87:0] command);
    integer idx;
    begin
      for (idx = 10; idx >= 0; idx = idx - 1)
        send(command[idx*8+:8]);
      send(10);
      repeat (200) @(negedge clk);
    end
  endtask

  task ramp;
    integer step;
    reg [7:0] previous;
    begin
      previous = 0;
      for (step = 1; step <= 15; step = step + 1) begin
        milliseconds = milliseconds + 4000;
        repeat (160) @(negedge clk);
        if (dut.duty < previous)
          $fatal(1, "Sunrise duty decreased");
        previous = dut.duty;
        if (step == 15) repeat (4000) @(negedge clk);
      end
      if (dut.duty != 255 || buzzer !== 1'b1)
        $fatal(1, "Alarm signal did not start");
    end
  endtask

  task emit_window(input integer level);
    integer idx;
    begin
      for (idx = 0; idx < 512; idx = idx + 1) begin
        audio_sample = idx % 2 == 0 ? level : -level;
        audio_ready = 1;
        wait (dut.mmio_read && dut.addr == 32'h10000024);
        @(negedge clk);
        audio_ready = 0;
        repeat (12) @(negedge clk);
      end
    end
  endtask

  task expect_text(input [8*64-1:0] expected, input integer length);
    integer idx;
    begin
      wait (output_length >= length);
      @(negedge clk);
      if (output_length != length)
        $fatal(1, "Unexpected output length %0d (expected %0d)", output_length, length);
      for (idx = 0; idx < length; idx = idx + 1)
        if (output_bytes[idx] !== expected[(length-1-idx)*8+:8])
          $fatal(1, "Output byte %0d incorrect: %h expected %h",
                 idx, output_bytes[idx], expected[(length-1-idx)*8+:8]);
      output_length = 0;
    end
  endtask

  initial begin
    force dut.milliseconds = milliseconds;
    force dut.mic_ready = audio_ready;
    force dut.mic_sample = audio_sample;
    repeat (3) @(negedge clk);
    reset = 0;
    repeat (200) @(negedge clk);
    for (i = 9; i >= 0; i = i - 1)
      send(SET_TIME[i*8+:8]);
    send(13);
    send(10);
    alarm_command(BAD_ALARM);
    if (dut.core.registers.regs[19] !== 32'hffffffff)
      $fatal(1, "Firmware accepted invalid time");
    alarm_command(SET_ALARM);
    ramp;
    expect_text("N 07:31 peak=000000 cnt=000000\015\012", 32);
    milliseconds = milliseconds + 700;
    repeat (200) @(negedge clk);
    if (buzzer !== 1'b0 || dut.duty != 255)
      $fatal(1, "Quiet listening interval did not preserve light");
    emit_window(0);
    if (output_length != 0)
      $fatal(1, "Silence triggered a clap");
    emit_window(2000);
    expect_text("CLAP\015\012WOKE_UP\015\012", 15);
    if (buzzer || dut.duty != 0)
      $fatal(1, "Clap did not stop alarm");

    alarm_command(NEXT_ALARM);
    if (dut.core.registers.regs[20] != 0)
      $fatal(1, "Future alarm started early");
    milliseconds = 120001;
    expect_text("N 07:32 peak=001996 cnt=000001\015\012", 32);
    repeat (200) @(negedge clk);
    if (dut.core.registers.regs[20] != 1)
      $fatal(1, "Armed alarm did not start at 07:32");
    send("S"); send("T"); send("O"); send("P"); send(10);
    expect_text("WOKE_UP\015\012", 9);
    if (buzzer || dut.duty != 0)
      $fatal(1, "STOP did not clear outputs");
    alarm_command(NEXT_ALARM);
    ramp;
    expect_text("N 07:33 peak=000000 cnt=000000\015\012", 32);
    milliseconds = milliseconds + 60000;
    expect_text("N 07:34 peak=000000 cnt=000000\015\012", 32);
    milliseconds = milliseconds + 60000;
    expect_text("N 07:35 peak=000000 cnt=000000\015\012NOREACT 07:35\015\012", 47);
    if (buzzer || dut.duty != 0)
      $fatal(1, "Timeout did not clear outputs");
    alarm_command(BUTTON_ALARM);
    if (dut.core.registers.regs[20] != 1)
      $fatal(1, "Button test alarm did not enter sunrise");
    buttons_n[0] = 0;
    expect_text("WOKE_UP\015\012", 9);
    if (buzzer || dut.duty != 0)
      $fatal(1, "Button did not clear outputs");
    $display("PASS alarm firmware");
    $finish;
  end

  initial begin
    #2000000;
    $fatal(1, "Firmware timeout at PC %h, output length %0d", dut.core.pc, output_length);
  end
endmodule
