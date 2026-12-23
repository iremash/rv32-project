`timescale 1ns/1ps
module tb_immgen;
  reg [31:0] inst;
  wire [31:0] imm;
  integer errors = 0;
  immgen dut(.inst(inst), .imm(imm));

  task check(input [31:0] i, input [31:0] exp);
    begin
      inst = i; #1;
      if (imm !== exp) begin
        $display("FAIL inst=%h got=%h exp=%h", i, imm, exp);
        errors = errors + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("build/immgen.vcd");
    $dumpvars(0, tb_immgen);
    check(32'hFFF00093, 32'hFFFFFFFF);  // addi x1, x0, -1
    check(32'h0020A423, 32'h00000008);  // sw x2, 8(x1)
    check(32'h00208463, 32'h00000008);  // beq x1, x2, +8
    check(32'hFE000EE3, 32'hFFFFFFFC);  // beq x0, x0, -4
    check(32'h123450B7, 32'h12345000);  // lui x1, 0x12345
    check(32'h008000EF, 32'h00000008);  // jal x1, +8
    if (errors == 0) $display("PASS");
    else $display("FAILED: %0d errors", errors);
    $finish;
  end
endmodule
