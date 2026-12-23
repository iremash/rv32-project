`timescale 1ns/1ps
module tb_cpu #(parameter PROGRAM = "src/program.hex");
  reg clk = 0;
  reg reset = 1;
  cpu #(.PROGRAM(PROGRAM)) dut(.clk(clk), .reset(reset));

  task tick;
    begin
      #5 clk = 1;
      #5 clk = 0;
    end
  endtask

  task expect_pc(input [31:0] expected);
    if (dut.pc !== expected)
      $fatal(1, "PC=%h expected=%h", dut.pc, expected);
  endtask

  task expect_inst(input [31:0] address, instruction);
    begin
      expect_pc(address);
      if (dut.inst !== instruction)
        $fatal(1, "PC=%h instruction=%h expected=%h", address, dut.inst, instruction);
    end
  endtask

  task restart;
    begin
      reset = 1;
      tick;
      expect_pc(0);
      reset = 0;
    end
  endtask

  task check_branch(
    input [2:0] condition,
    input [4:0] rs1, rs2,
    input [12:0] offset,
    input [31:0] target
  );
    begin
      dut.instructions.mem[4] = {offset[12], offset[10:5], rs2, rs1,
                                 condition, offset[4:1], offset[11], 7'b1100011};
      restart;
      repeat (4) tick;
      expect_pc(16);
      tick;
      if (dut.pc !== target)
        $fatal(1, "branch funct3=%b rs1=%d rs2=%d offset=%h PC=%h expected=%h",
               condition, rs1, rs2, offset, dut.pc, target);
    end
  endtask

  initial begin
    $dumpfile("build/cpu.vcd");
    $dumpvars(0, tb_cpu);
    restart;
    expect_inst(0, 32'h00500093); // addi x1, x0, 5
    tick;
    expect_inst(4, 32'h00102023); // sw x1, 0(x0)
    tick;
    expect_inst(8, 32'h00002103); // lw x2, 0(x0)
    tick;
    expect_inst(12, 32'h123451b7); // lui x3, 0x12345
    tick;
    expect_inst(16, 32'h00001217); // auipc x4, 1
    tick;
    expect_inst(20, 32'h0000006f);
    if (dut.registers.regs[1] !== 32'd5 ||
        dut.registers.regs[3] !== 32'h12345000 ||
        dut.registers.regs[4] !== 32'h00001010)
      $fatal(1, "src/program.hex final registers");
    if (dut.registers.regs[2] !== 32'd5) $fatal(1, "sw/lw round trip");

    dut.instructions.mem[3] = 32'hfff00193; // addi x3, x0, -1
    check_branch(3'b000, 1, 2, 13'd8, 24);
    check_branch(3'b000, 1, 3, -13'sd8, 20);
    check_branch(3'b001, 1, 3, -13'sd8, 8);
    check_branch(3'b001, 1, 2, 13'd8, 20);
    check_branch(3'b100, 3, 1, -13'sd8, 8);
    check_branch(3'b100, 1, 3, 13'd8, 20);
    check_branch(3'b101, 1, 2, 13'd8, 24);
    check_branch(3'b101, 3, 1, -13'sd8, 20);
    check_branch(3'b110, 1, 3, -13'sd8, 8);
    check_branch(3'b110, 3, 1, 13'd8, 20);
    check_branch(3'b111, 3, 1, 13'd8, 24);
    check_branch(3'b111, 1, 3, -13'sd8, 20);

    check_branch(3'b000, 1, 2, -13'sd8, 8);
    check_branch(3'b001, 1, 3, 13'd8, 24);
    check_branch(3'b100, 3, 1, 13'd8, 24);
    check_branch(3'b101, 1, 2, -13'sd8, 8);
    check_branch(3'b110, 1, 3, 13'd8, 24);
    check_branch(3'b111, 3, 1, -13'sd8, 8);

    dut.instructions.mem[4] = 32'h0080026f; // jal x4, +8
    dut.instructions.mem[6] = 32'h018082e7; // jalr x5, 24(x1)
    dut.instructions.mem[7] = 32'h00402023; // sw x4, 0(x0)
    dut.instructions.mem[8] = 32'h00002003; // lw x0, 0(x0)
    dut.instructions.mem[9] = 32'h00000313; // addi x6, x0, 0
    restart;
    repeat (5) tick;
    expect_pc(24);
    if (dut.registers.regs[4] !== 32'd20) $fatal(1, "jal link");
    tick;
    expect_pc(28);
    if (dut.registers.regs[5] !== 32'd28) $fatal(1, "jalr link");
    repeat (3) tick;
    if (dut.registers.regs[0] !== 32'd0 || dut.registers.regs[6] !== 32'd0)
      $fatal(1, "x0 changed after lw");

    $display("PASS");
    $finish;
  end
endmodule
