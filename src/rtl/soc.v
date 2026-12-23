module soc #(
  parameter PROGRAM = "src/program.hex",
  parameter CLK_HZ = 27000000,
  parameter SYNC_DMEM = 0,
  parameter PROGRAM_ADDR_BITS = 8,
  parameter MIC_ENABLE = 0,
  parameter MIC_RIGHT = 0,
  parameter MACHINE_IRQ = 0
)(
  input clk, reset, uart_rx_pin, mic_data,
  input [1:0] buttons_n,
  output uart_tx_pin, pwm_pin, mic_clk,
  output reg buzzer,
  output [5:0] led_n
);
  localparam UART_CLKS_PER_BIT = (CLK_HZ + 57600) / 115200;
  localparam [31:0] UART_TX = 32'h10000000, UART_STATUS = 32'h10000004;
  localparam [31:0] UART_RX = 32'h10000008;
  localparam [31:0] GPIO_LEDS = 32'h1000000c;
  localparam [31:0] TIMER_MS = 32'h10000010;
  localparam [31:0] PWM_DUTY = 32'h10000014;
  localparam [31:0] BUTTONS = 32'h10000018;
  localparam [31:0] BUZZER = 32'h1000001c;

  localparam [31:0] MIC_STATUS = 32'h10000020, MIC_SAMPLE = 32'h10000024;

  wire mic_ready;
  wire signed [19:0] mic_sample;
  wire tx_busy, rx_ready;
  wire [7:0] rx_data;
  reg [5:0] leds;
  wire [31:0] milliseconds;
  reg [7:0] duty;
  wire [1:0] pressed;
  wire [31:0] addr, write_data;
  wire mmio_read, mmio_write;
  reg [31:0] read_data;
  wire timer_event, button_event;
  generate
    if (MACHINE_IRQ) begin : events
      reg [31:0] previous_ms;
      reg [1:0] previous_buttons;
      always @(posedge clk) begin
        if (reset) begin
          previous_ms <= 0;
          previous_buttons <= 0;
        end else begin
          previous_ms <= milliseconds;
          previous_buttons <= pressed;
        end
      end
      assign timer_event = milliseconds != previous_ms;
      assign button_event = |(pressed & ~previous_buttons);
    end else begin : no_events
      assign timer_event = 1'b0;
      assign button_event = 1'b0;
    end
  endgenerate

  cpu #(.PROGRAM(PROGRAM), .MMIO_ENABLE(1), .SYNC_DMEM(SYNC_DMEM),
        .PROGRAM_ADDR_BITS(PROGRAM_ADDR_BITS), .MACHINE_IRQ(MACHINE_IRQ)) core(
    .clk(clk), .reset(reset), .timer_event(timer_event), .button_event(button_event),
    .mmio_addr(addr), .mmio_write_data(write_data),
    .mmio_read(mmio_read), .mmio_write(mmio_write), .mmio_read_data(read_data)
  );

  uart_tx #(.CLKS_PER_BIT(UART_CLKS_PER_BIT)) transmitter(
    .clk(clk), .reset(reset), .start(mmio_write && addr == UART_TX),
    .data(write_data[7:0]), .tx(uart_tx_pin), .busy(tx_busy)
  );

  uart_rx #(.CLKS_PER_BIT(UART_CLKS_PER_BIT)) receiver(
    .clk(clk), .reset(reset), .rx(uart_rx_pin),
    .consume(mmio_read && addr == UART_RX), .data(rx_data), .ready(rx_ready)
  );

  assign led_n = ~leds;
  always @(posedge clk) begin
    if (reset)
      leds <= 0;
    else if (mmio_write && addr == GPIO_LEDS)
      leds <= write_data[5:0];
  end

  timer_ms #(.CLKS_PER_MS(CLK_HZ / 1000)) timer(
    .clk(clk), .reset(reset), .milliseconds(milliseconds)
  );

  always @(posedge clk) begin
    if (reset)
      duty <= 0;
    else if (mmio_write && addr == PWM_DUTY)
      duty <= write_data[7:0];
  end

  pwm pulse_width_modulator(.clk(clk), .reset(reset), .duty(duty), .pin(pwm_pin));

  genvar button;
  generate
    for (button = 0; button < 2; button = button + 1) begin : button_inputs
      debounce_button #(.STABLE_CLKS(15 * (CLK_HZ / 1000))) filter(
        .clk(clk), .reset(reset), .pin_n(buttons_n[button]), .pressed(pressed[button])
      );
    end
  endgenerate

  always @(posedge clk) begin
    if (reset)
      buzzer <= 1'b0;
    else if (mmio_write && addr == BUZZER)
      buzzer <= write_data[0];
  end

  generate
    if (MIC_ENABLE) begin : audio
      pdm_cic #(.RIGHT_CHANNEL(MIC_RIGHT)) microphone(
        .clk(clk), .reset(reset), .pdm_data(mic_data), .pdm_clk(mic_clk),
        .consume(mmio_read && addr == MIC_SAMPLE), .sample(mic_sample), .ready(mic_ready)
      );
    end else begin : no_audio
      assign mic_clk = 1'b0;
      assign mic_ready = 1'b0;
      assign mic_sample = 20'sd0;
    end
  endgenerate

  always @(*) begin
    read_data = 32'd0;
    if (mmio_read) begin
      case (addr)
        UART_STATUS: read_data = {30'd0, rx_ready, tx_busy};
        UART_RX: read_data = {24'd0, rx_data};
        GPIO_LEDS: read_data = {26'd0, leds};
        TIMER_MS: read_data = milliseconds;
        PWM_DUTY: read_data = {24'd0, duty};
        BUTTONS: read_data = {30'd0, pressed};
        BUZZER: read_data = {31'd0, buzzer};
        MIC_STATUS: read_data = {31'd0, mic_ready};
        MIC_SAMPLE: read_data = {{12{mic_sample[19]}}, mic_sample};
        default: begin end
      endcase
    end
  end
endmodule
