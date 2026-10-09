`timescale 1ns/1ps
module tb_inverter;
  reg  a;
  wire y;
  integer errors = 0;

  inverter dut(.a(a), .y(y));

  initial begin
    $dumpfile("build/inverter.vcd");
    $dumpvars(0, tb_inverter);

    a = 0; #10;
    if (y !== 1'b1) begin $display("FAIL: a=0, y=%b", y); errors = errors + 1; end

    a = 1; #10;
    if (y !== 1'b0) begin $display("FAIL: a=1, y=%b", y); errors = errors + 1; end

    if (errors == 0) $display("PASS");
    else             $display("FAILED: %0d errors", errors);
    $finish;
  end
endmodule
