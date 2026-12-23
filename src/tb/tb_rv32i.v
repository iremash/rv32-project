`timescale 1ns/1ps
module tb_rv32i #(parameter SYNC_DMEM = 0);
  reg clk = 0;
  reg reset = 1;
  reg [31:0] result;
  cpu #(.PROGRAM("src/programs/rv32i.hex"), .SYNC_DMEM(SYNC_DMEM)) dut(.clk(clk), .reset(reset));

  always #5 clk = !clk;

  task check_trap(input integer test_number, image_index, input [3:0] expected_cause);
    begin
      @(negedge clk);
      reset = 1;
      dut.instructions.mem[0] = dut.instructions.mem[image_index];
      @(negedge clk);
      reset = 0;
      repeat (2) @(negedge clk);
      if (dut.trapped !== 1'b1 || dut.trap_cause !== expected_cause || dut.pc !== 32'd0)
        $fatal(1, "FAIL test %0d: trapped=%b cause=%d PC=%h",
               test_number, dut.trapped, dut.trap_cause, dut.pc);
    end
  endtask

  initial begin
    @(negedge clk);
    reset = 0;
    begin : wait_for_result
      forever begin
        @(posedge clk);
        if (dut.mem_write && dut.funct3 == 3'b010 && dut.alu_result == 32'd0) begin
          @(negedge clk);
          result = dut.data_memory.mem[0];
          disable wait_for_result;
        end
      end
    end

    if (result !== 32'd1) $fatal(1, "FAIL test %0d", result);
    check_trap(40, 254, 4'd11); // ecall
    check_trap(41, 255, 4'd3);  // ebreak
    $display("PASS");
    $finish;
  end

  initial begin
    #10000;
    $fatal(1, "FAIL timeout in test %0d (PC=%h)", dut.registers.regs[31], dut.pc);
  end
endmodule
