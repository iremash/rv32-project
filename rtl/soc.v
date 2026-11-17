module soc #(
  parameter PROGRAM = "program.hex",
  parameter CLK_HZ = 27000000
)(
  input clk, reset,
  output uart_tx_pin
);
  localparam UART_CLKS_PER_BIT = (CLK_HZ + 57600) / 115200;
  localparam [31:0] UART_TX = 32'h10000000, UART_STATUS = 32'h10000004;
  wire tx_busy;

  wire [31:0] addr, write_data;
  wire mmio_read, mmio_write;
  reg [31:0] read_data;

  cpu #(.PROGRAM(PROGRAM), .MMIO_ENABLE(1)) core(
    .clk(clk), .reset(reset), .mmio_addr(addr), .mmio_write_data(write_data),
    .mmio_read(mmio_read), .mmio_write(mmio_write), .mmio_read_data(read_data)
  );

  uart_tx #(.CLKS_PER_BIT(UART_CLKS_PER_BIT)) transmitter(
    .clk(clk), .reset(reset), .start(mmio_write && addr == UART_TX),
    .data(write_data[7:0]), .tx(uart_tx_pin), .busy(tx_busy)
  );

  always @(*) begin
    read_data = 32'd0;
    if (mmio_read) begin
      case (addr)
        UART_STATUS: read_data = {31'd0, tx_busy};
        default: begin end
      endcase
    end
  end
endmodule
