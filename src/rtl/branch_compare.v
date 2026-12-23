module branch_compare(
  input [31:0] rs1, rs2,
  output equal, less_signed, less_unsigned
);
  assign equal = (rs1 == rs2);
  assign less_signed = ($signed(rs1) < $signed(rs2));
  assign less_unsigned = (rs1 < rs2);
endmodule
