module dmem #(
  parameter ADDR_BITS = 8,
  parameter SYNC_READ = 0
)(
  input clk,
  input mem_read, mem_write,
  input [2:0] funct3,
  input [31:0] addr, write_data,
  output reg [31:0] read_data
);
  (* ram_style = SYNC_READ ? "block" : "auto" *) reg [31:0] mem [0:(1 << ADDR_BITS)-1];
  wire [ADDR_BITS-1:0] index = addr[ADDR_BITS+1:2];
  wire [1:0] byte_offset = addr[1:0];
  wire in_range = (addr[31:ADDR_BITS+2] == 0);
  wire [31:0] word_data;

  generate
    if (SYNC_READ) begin : synchronous
      reg [31:0] sampled_word;
      always @(posedge clk) begin
        if (mem_read)
          sampled_word <= mem[index];
      end
      assign word_data = sampled_word;
    end else begin : asynchronous
      assign word_data = mem[index];
    end
  endgenerate
  wire [7:0] selected_byte = word_data[8 * byte_offset +: 8];
  wire [15:0] selected_half = word_data[16 * byte_offset[1] +: 16];

  // Misaligned and out-of-range reads return zero, and writes are ignored.
  always @(*) begin
    read_data = 32'd0;
    if (mem_read && in_range) begin
      case (funct3)
        3'b000: read_data = {{24{selected_byte[7]}}, selected_byte};
        3'b001: if (!byte_offset[0])
                  read_data = {{16{selected_half[15]}}, selected_half};
        3'b010: if (byte_offset == 2'b00) read_data = word_data;
        3'b100: read_data = {24'd0, selected_byte};
        3'b101: if (!byte_offset[0]) read_data = {16'd0, selected_half};
        default: read_data = 32'd0;
      endcase
    end
  end

  always @(posedge clk) begin
    if (mem_write && in_range) begin
      case (funct3)
        3'b000: mem[index][8 * byte_offset +: 8] <= write_data[7:0];
        3'b001: if (!byte_offset[0])
                  mem[index][16 * byte_offset[1] +: 16] <= write_data[15:0];
        3'b010: if (byte_offset == 2'b00) mem[index] <= write_data;
        default: begin end
      endcase
    end
  end
endmodule
