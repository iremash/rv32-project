module soc #(
  parameter PROGRAM = "program.hex",
  parameter CLK_HZ = 27000000
)(
  input clk, reset
);
  wire [31:0] addr, write_data;
  wire mmio_read, mmio_write;
  reg [31:0] read_data;

  cpu #(.PROGRAM(PROGRAM), .MMIO_ENABLE(1)) core(
    .clk(clk), .reset(reset), .mmio_addr(addr), .mmio_write_data(write_data),
    .mmio_read(mmio_read), .mmio_write(mmio_write), .mmio_read_data(read_data)
  );

  always @(*) begin
    read_data = 32'd0;
    if (mmio_read) begin
      case (addr)
        default: begin end
      endcase
    end
  end
endmodule
