module immgen(input [31:0] inst, output reg [31:0] imm);
  always @(*) begin
    case (inst[6:0])
      7'b0010011, 7'b0000011, 7'b1100111:   // I-тип: addi, lw, jalr
        imm = {{20{inst[31]}}, inst[31:20]};
      7'b0100011:                           // S-тип: sw
        imm = {{20{inst[31]}}, inst[31:25], inst[11:7]};
      7'b1100011:                           // B-тип: beq, bne
        imm = {{19{inst[31]}}, inst[31], inst[7], inst[30:25], inst[11:8], 1'b0};
      7'b0110111, 7'b0010111:               // U-тип: lui, auipc
        imm = {inst[31:12], 12'b0};
      7'b1101111:                           // J-тип: jal
        imm = {{11{inst[31]}}, inst[31], inst[19:12], inst[20], inst[30:21], 1'b0};
      default: imm = 32'd0;
    endcase
  end
endmodule
