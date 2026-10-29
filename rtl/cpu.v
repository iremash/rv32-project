module cpu #(
  parameter PROGRAM = "program.hex"
)(
  input clk, reset
);
  reg [31:0] pc;
  reg [31:0] pc_next;
  reg trapped;
  reg [3:0] trap_cause;
  wire [31:0] pc_plus4 = pc + 32'd4;
  wire [31:0] inst;
  wire [2:0] funct3 = inst[14:12];
  wire [31:0] imm, rs1_data, rs2_data;
  wire reg_write, alu_a_sel, alu_b_sel, mem_read, mem_write, branch, jump, jalr;
  wire [3:0] alu_op;
  wire [1:0] wb_sel;
  wire [31:0] alu_result, mem_data;
  reg [31:0] writeback;
  wire equal, less_signed, less_unsigned;
  reg branch_condition;

  wire environment_call = (inst == 32'h00000073);
  wire breakpoint = (inst == 32'h00100073);

  // The simulator exposes synchronous traps by stopping at the faulting PC.
  always @(posedge clk) begin
    if (reset) begin
      pc         <= 32'd0;
      trapped    <= 1'b0;
      trap_cause <= 4'd0;
    end else if (!trapped) begin
      if (environment_call || breakpoint) begin
        trapped    <= 1'b1;
        trap_cause <= breakpoint ? 4'd3 : 4'd11;
      end else begin
        pc <= pc_next;
      end
    end
  end

  imem #(.PROGRAM(PROGRAM)) instructions(.pc(pc), .inst(inst));
  immgen immediates(.inst(inst), .imm(imm));
  control decoder(
    .opcode(inst[6:0]), .funct3(funct3), .inst30(inst[30]),
    .reg_write(reg_write), .alu_a_sel(alu_a_sel), .alu_b_sel(alu_b_sel),
    .alu_op(alu_op), .mem_read(mem_read), .mem_write(mem_write),
    .wb_sel(wb_sel), .branch(branch), .jump(jump), .jalr(jalr)
  );
  regfile registers(
    .clk(clk), .we(reg_write && !reset && !trapped),
    .rs1(inst[19:15]), .rs2(inst[24:20]), .rd(inst[11:7]),
    .wd(writeback), .rd1(rs1_data), .rd2(rs2_data)
  );
  alu execute(
    .a(alu_a_sel ? pc : rs1_data), .b(alu_b_sel ? imm : rs2_data),
    .op(alu_op), .y(alu_result)
  );
  dmem data_memory(
    .clk(clk), .mem_read(mem_read), .mem_write(mem_write && !reset && !trapped),
    .funct3(funct3), .addr(alu_result), .write_data(rs2_data), .read_data(mem_data)
  );
  branch_compare compare(
    .rs1(rs1_data), .rs2(rs2_data), .equal(equal),
    .less_signed(less_signed), .less_unsigned(less_unsigned)
  );

  always @(*) begin
    case (funct3)
      3'b000: branch_condition = equal;
      3'b001: branch_condition = !equal;
      3'b100: branch_condition = less_signed;
      3'b101: branch_condition = !less_signed;
      3'b110: branch_condition = less_unsigned;
      3'b111: branch_condition = !less_unsigned;
      default: branch_condition = 1'b0;
    endcase
  end

  always @(*) begin
    if (jalr)                               pc_next = (rs1_data + imm) & 32'hfffffffe;
    else if (jump || (branch && branch_condition)) pc_next = pc + imm;
    else                                    pc_next = pc_plus4;
  end

  always @(*) begin
    case (wb_sel)
      2'd1: writeback = mem_data;
      2'd2: writeback = pc_plus4;
      2'd3: writeback = imm;
      default: writeback = alu_result;
    endcase
  end
endmodule
