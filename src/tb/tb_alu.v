`timescale 1ns/1ps
module tb_alu;
  reg [31:0] a, b;
  reg [3:0] op;
  wire [31:0] y;
  integer errors = 0;
  alu dut(.a(a), .b(b), .op(op), .y(y));

  task check(input [3:0] o, input [31:0] x, input [31:0] z, input [31:0] exp);
    begin
      op = o; a = x; b = z; #1;
      if (y !== exp) begin
        $display("FAIL op=%0d a=%h b=%h got=%h exp=%h", o, x, z, y, exp);
        errors = errors + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("build/alu.vcd");
    $dumpvars(0, tb_alu);
    check(0, 5, 7, 12);
    check(0, 32'hFFFFFFFF, 1, 0);
    check(1, 5, 7, 32'hFFFFFFFE);
    check(2, 32'hF0F0F0F0, 32'h0FF00FF0, 32'h00F000F0);
    check(3, 32'hF0F0F0F0, 32'h0FF00FF0, 32'hFFF0FFF0);
    check(4, 32'hFFFF0000, 32'h0F0F0F0F, 32'hF0F00F0F);
    check(5, 1, 31, 32'h80000000);
    check(6, 32'h80000000, 31, 1);
    check(7, 32'h80000000, 31, 32'hFFFFFFFF);
    check(8, 32'hFFFFFFFF, 1, 1);
    check(9, 32'hFFFFFFFF, 1, 0);
    check(8, 5, 5, 0);
    if (errors == 0) $display("PASS");
    else $display("FAILED: %0d errors", errors);
    $finish;
  end
endmodule
