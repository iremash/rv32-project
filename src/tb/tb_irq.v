`timescale 1ns/1ps
module tb_irq;
  reg clk = 0, reset = 1, timer = 0, button = 0;

  cpu #(.PROGRAM("build/irq.hex"), .MACHINE_IRQ(1)) dut(
    .clk(clk), .reset(reset), .timer_event(timer), .button_event(button),
    .mmio_read_data(32'd0)
  );
  always #5 clk = !clk;

  task expect_handler(input [31:0] cause, count);
    reg [31:0] interrupted_pc;
    begin
      wait (dut.take_interrupt);
      interrupted_pc = dut.pc;
      @(posedge clk);
      @(negedge clk);
      if (dut.pc !== 32'h100)
        $fatal(1, "Incorrect interrupt vector");
      wait (dut.returning);
      @(posedge clk);
      @(negedge clk);
      if (dut.pc !== interrupted_pc || dut.registers.regs[10] !== cause ||
          dut.registers.regs[11] !== interrupted_pc ||
          dut.registers.regs[12] !== 32'h80 || dut.registers.regs[13] !== count)
        $fatal(1, "Incorrect cause, saved PC, status or interrupt count");
    end
  endtask

  initial begin
    repeat (2) @(negedge clk);
    reset = 0;
    // The timer event arrives before MIE is set, and must remain pending.
    timer = 1;
    @(negedge clk);
    timer = 0;
    expect_handler(32'h80000007, 1);
    repeat (8) @(negedge clk);
    button = 1;
    @(negedge clk);
    button = 0;
    expect_handler(32'h8000000b, 2);
    repeat (8) @(negedge clk);
    if (dut.trapped || dut.registers.regs[13] !== 2)
      $fatal(1, "Interrupt repeated or main program trapped");
    $display("PASS CSR and interrupts");
    $finish;
  end

  initial begin
    #2000;
    $fatal(1, "IRQ timeout");
  end
endmodule
