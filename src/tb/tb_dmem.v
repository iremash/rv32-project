`timescale 1ns/1ps
module tb_dmem;
  reg clk = 0;
  reg mem_read = 0, mem_write = 0;
  reg [2:0] funct3;
  reg [31:0] addr, write_data;
  wire [31:0] read_data;
  dmem dut(.clk(clk), .mem_read(mem_read), .mem_write(mem_write),
           .funct3(funct3), .addr(addr), .write_data(write_data), .read_data(read_data));

  task store(input [2:0] size, input [31:0] address, value);
    begin
      funct3 = size;
      addr = address;
      write_data = value;
      mem_write = 1;
      #5 clk = 1;
      #5 clk = 0;
      mem_write = 0;
    end
  endtask

  task load(input [2:0] size, input [31:0] address, expected);
    begin
      funct3 = size;
      addr = address;
      mem_read = 1;
      #1;
      if (read_data !== expected)
        $fatal(1, "funct3=%b addr=%h read=%h expected=%h", size, address, read_data, expected);
      mem_read = 0;
    end
  endtask

  initial begin
    $dumpfile("build/dmem.vcd");
    $dumpvars(0, tb_dmem);
    store(3'b010, 0, 32'h80ff7f01);
    load(3'b010, 0, 32'h80ff7f01);
    load(3'b000, 0, 32'h01);
    load(3'b000, 1, 32'h7f);
    load(3'b000, 2, 32'hffffffff);
    load(3'b000, 3, 32'hffffff80);
    load(3'b100, 3, 32'h80);
    load(3'b001, 0, 32'h7f01);
    load(3'b001, 2, 32'hffff80ff);
    load(3'b101, 2, 32'h80ff);

    store(3'b000, 1, 32'hab);
    load(3'b010, 0, 32'h80ffab01);
    store(3'b001, 2, 32'hcdef);
    load(3'b010, 0, 32'hcdefab01);

    store(3'b010, 2, 0);
    store(3'b001, 1, 0);
    store(3'b010, 1024, 0);
    load(3'b010, 2, 0);
    load(3'b001, 1, 0);
    load(3'b101, 3, 0);
    load(3'b010, 1024, 0);
    load(3'b010, 0, 32'hcdefab01);

    $display("PASS");
    $finish;
  end
endmodule
