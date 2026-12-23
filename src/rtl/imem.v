module imem #(
  parameter ADDR_BITS = 8,
  parameter PROGRAM = "src/program.hex"
)(
  input [31:0] pc,
  output [31:0] inst
);
  reg [31:0] mem [0:(1 << ADDR_BITS)-1];

  initial $readmemh(PROGRAM, mem);

  assign inst = mem[pc[ADDR_BITS+1:2]];
endmodule
