module control(
  input [6:0] opcode,
  input [2:0] funct3,
  input       inst30,
  output reg       reg_write,
  output reg       alu_a_sel,  // 0: rs1, 1: PC
  output reg       alu_b_sel,  // 0: rs2, 1: immediate
  output reg [3:0] alu_op,
  output reg       mem_read,
  output reg       mem_write,
  output reg [1:0] wb_sel,
  output reg       branch,
  output reg       jump,
  output reg       jalr        // Selects the register-relative target when jump is set.
);
  // Operation codes match alu.v.
  localparam ADD = 4'd0, SUB = 4'd1, AND_ = 4'd2, OR_ = 4'd3, XOR_ = 4'd4,
             SLL = 4'd5, SRL = 4'd6, SRA = 4'd7, SLT = 4'd8, SLTU = 4'd9;
  localparam WB_ALU = 2'd0, WB_MEM = 2'd1, WB_PC4 = 2'd2, WB_IMM = 2'd3;
  localparam OP_REG = 7'b0110011, OP_IMM = 7'b0010011, OP_LOAD = 7'b0000011,
             OP_STORE = 7'b0100011, OP_BRANCH = 7'b1100011, OP_JAL = 7'b1101111,
             OP_JALR = 7'b1100111, OP_LUI = 7'b0110111, OP_AUIPC = 7'b0010111,
             OP_MISC_MEM = 7'b0001111;

  always @(*) begin
    reg_write = 1'b0;
    alu_a_sel = 1'b0;
    alu_b_sel = 1'b0;
    alu_op    = ADD;
    mem_read  = 1'b0;
    mem_write = 1'b0;
    wb_sel    = WB_ALU;
    branch    = 1'b0;
    jump      = 1'b0;
    jalr      = 1'b0;

    case (opcode)
      OP_REG, OP_IMM: begin
        reg_write = 1'b1;
        alu_b_sel = (opcode == OP_IMM);
        case (funct3)
          3'b000: alu_op = ((opcode == OP_REG) && inst30) ? SUB : ADD;
          3'b001: alu_op = SLL;
          3'b010: alu_op = SLT;
          3'b011: alu_op = SLTU;
          3'b100: alu_op = XOR_;
          3'b101: alu_op = inst30 ? SRA : SRL;
          3'b110: alu_op = OR_;
          3'b111: alu_op = AND_;
          default: alu_op = ADD;
        endcase
      end
      OP_LOAD: begin
        reg_write = 1'b1;
        alu_b_sel = 1'b1;
        mem_read  = 1'b1;
        wb_sel    = WB_MEM;
      end
      OP_STORE: begin
        alu_b_sel = 1'b1;
        mem_write = 1'b1;
      end
      OP_BRANCH: begin
        branch = 1'b1;
        // The branch logic uses funct3 to interpret the comparison result.
        case (funct3)
          3'b100, 3'b101: alu_op = SLT;
          3'b110, 3'b111: alu_op = SLTU;
          default:        alu_op = SUB;
        endcase
      end
      OP_JAL, OP_JALR: begin
        reg_write = 1'b1;
        alu_a_sel = (opcode == OP_JAL);
        alu_b_sel = 1'b1;
        wb_sel    = WB_PC4;
        jump      = 1'b1;
        jalr      = (opcode == OP_JALR);
      end
      OP_LUI: begin
        reg_write = 1'b1;
        wb_sel    = WB_IMM;
      end
      OP_AUIPC: begin
        reg_write = 1'b1;
        alu_a_sel = 1'b1;
        alu_b_sel = 1'b1;
      end
      OP_MISC_MEM: begin end // FENCE: accesses already complete in program order.
      default: begin end
    endcase
  end
endmodule
