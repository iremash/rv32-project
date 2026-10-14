`timescale 1ns/1ps
module tb_regfile;
  reg clk = 0, we;
  reg [4:0] rs1, rs2, rd;
  reg [31:0] wd;
  wire [31:0] rd1, rd2;
  integer errors = 0;
  regfile dut(.clk(clk), .we(we), .rs1(rs1), .rs2(rs2), .rd(rd), .wd(wd), .rd1(rd1), .rd2(rd2));
  always #5 clk = ~clk;

  task write(input [4:0] r, input [31:0] v);
    begin rd = r; wd = v; we = 1; @(posedge clk); #1; we = 0; end
  endtask

  task expect2(input [4:0] a, input [4:0] b, input [31:0] ea, input [31:0] eb);
    begin
      rs1 = a; rs2 = b; #1;
      if (rd1 !== ea || rd2 !== eb) begin
        $display("FAIL x%0d=%h (exp %h), x%0d=%h (exp %h)", a, rd1, ea, b, rd2, eb);
        errors = errors + 1;
      end
    end
  endtask

  initial begin
    $dumpfile("build/regfile.vcd");
    $dumpvars(0, tb_regfile);
    we = 0; rs1 = 0; rs2 = 0; rd = 0; wd = 0;
    #12;
    write(5, 32'hDEADBEEF);
    write(31, 32'h12345678);
    expect2(5, 31, 32'hDEADBEEF, 32'h12345678);
    write(0, 32'hFFFFFFFF);
    expect2(0, 0, 0, 0);
    rd = 7; wd = 32'hAAAAAAAA; we = 0; @(posedge clk); #1;
    expect2(7, 5, 0, 32'hDEADBEEF);
    if (errors == 0) $display("PASS");
    else $display("FAILED: %0d errors", errors);
    $finish;
  end
endmodule
