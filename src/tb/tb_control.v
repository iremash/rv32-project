`timescale 1ns/1ps
module tb_control;
  reg [31:0] inst;
  wire reg_write, alu_a_sel, alu_b_sel, mem_read, mem_write, branch, jump, jalr;
  wire [3:0] alu_op;
  wire [1:0] wb_sel;

  control dut(
    .opcode(inst[6:0]), .funct3(inst[14:12]), .inst30(inst[30]),
    .reg_write(reg_write), .alu_a_sel(alu_a_sel), .alu_b_sel(alu_b_sel),
    .alu_op(alu_op), .mem_read(mem_read), .mem_write(mem_write),
    .wb_sel(wb_sel), .branch(branch), .jump(jump), .jalr(jalr)
  );

  task check(
    input [31:0] instruction,
    input [2:0]  expected_operands,  // reg_write, alu_a_sel, alu_b_sel
    input [3:0]  expected_alu,
    input [1:0]  expected_memory,    // mem_read, mem_write
    input [1:0]  expected_wb,
    input [2:0]  expected_flow       // branch, jump, jalr
  );
    begin
      inst = instruction;
      #1;
      if ({reg_write, alu_a_sel, alu_b_sel, alu_op, mem_read, mem_write,
           wb_sel, branch, jump, jalr} !==
          {expected_operands, expected_alu, expected_memory, expected_wb, expected_flow})
        $fatal(1, "inst=%h: reg/a/b=%b alu=%d mem=%b wb=%d branch/jump/jalr=%b",
               inst, {reg_write, alu_a_sel, alu_b_sel}, alu_op, {mem_read, mem_write},
               wb_sel, {branch, jump, jalr});
    end
  endtask

  initial begin
    $dumpfile("build/control.vcd");
    $dumpvars(0, tb_control);

    check(32'h003100b3, 3'b100, 4'd0, 2'b00, 2'd0, 3'b000); // add
    check(32'h403100b3, 3'b100, 4'd1, 2'b00, 2'd0, 3'b000); // sub
    check(32'hfff10093, 3'b101, 4'd0, 2'b00, 2'd0, 3'b000); // addi x1, x2, -1
    check(32'h003150b3, 3'b100, 4'd6, 2'b00, 2'd0, 3'b000); // srl
    check(32'h403150b3, 3'b100, 4'd7, 2'b00, 2'd0, 3'b000); // sra
    check(32'h00315093, 3'b101, 4'd6, 2'b00, 2'd0, 3'b000); // srli
    check(32'h40315093, 3'b101, 4'd7, 2'b00, 2'd0, 3'b000); // srai
    check(32'h00311093, 3'b101, 4'd5, 2'b00, 2'd0, 3'b000); // slli
    check(32'hfff14093, 3'b101, 4'd4, 2'b00, 2'd0, 3'b000); // xori
    check(32'h00412083, 3'b101, 4'd0, 2'b10, 2'd1, 3'b000); // lw
    check(32'h00312223, 3'b001, 4'd0, 2'b01, 2'd0, 3'b000); // sw
    check(32'h00310463, 3'b000, 4'd1, 2'b00, 2'd0, 3'b100); // beq
    check(32'h00314463, 3'b000, 4'd8, 2'b00, 2'd0, 3'b100); // blt
    check(32'h00317463, 3'b000, 4'd9, 2'b00, 2'd0, 3'b100); // bgeu
    check(32'h008000ef, 3'b111, 4'd0, 2'b00, 2'd2, 3'b010); // jal
    check(32'h004100e7, 3'b101, 4'd0, 2'b00, 2'd2, 3'b011); // jalr
    check(32'h123450b7, 3'b100, 4'd0, 2'b00, 2'd3, 3'b000); // lui
    check(32'h12345097, 3'b111, 4'd0, 2'b00, 2'd0, 3'b000); // auipc
    check(32'hffffffff, 3'b000, 4'd0, 2'b00, 2'd0, 3'b000); // unknown opcode

    $display("PASS");
    $finish;
  end
endmodule
