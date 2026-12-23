module machine_csr(
  input clk, reset, timer_event, button_event,
  input can_interrupt, csr_write, set_bits, returning,
  input [11:0] address,
  input [31:0] source, pc,
  output reg [31:0] read_data,
  output reg valid_address,
  output take_interrupt,
  output [31:0] vector, return_pc
);
  localparam [11:0] MSTATUS = 12'h300, MIE = 12'h304, MTVEC = 12'h305,
                    MEPC = 12'h341, MCAUSE = 12'h342;
  reg [31:0] mtvec, mepc, mcause;
  reg global_enable, previous_enable, timer_enable, button_enable;
  reg timer_pending, button_pending;
  wire button_selected = button_enable && button_pending;
  wire timer_selected = timer_enable && timer_pending;
  wire [31:0] new_value = set_bits ? (source | read_data) : source;

  assign take_interrupt = can_interrupt && global_enable && (button_selected || timer_selected);
  assign vector = mtvec;
  assign return_pc = mepc;

  always @(*) begin
    read_data = 0;
    valid_address = 1'b1;
    case (address)
      MSTATUS: begin
        read_data[3] = global_enable;
        read_data[7] = previous_enable;
      end
      MIE: begin
        read_data[7] = timer_enable;
        read_data[11] = button_enable;
      end
      MTVEC: read_data = mtvec;
      MEPC: read_data = mepc;
      MCAUSE: read_data = mcause;
      default: valid_address = 1'b0;
    endcase
  end

  always @(posedge clk) begin
    if (reset) begin
      global_enable <= 0;
      previous_enable <= 0;
      timer_enable <= 0;
      button_enable <= 0;
      timer_pending <= 0;
      button_pending <= 0;
      mtvec <= 0;
      mepc <= 0;
      mcause <= 0;
    end else begin
      timer_pending <= timer_event || (timer_pending && !(take_interrupt && !button_selected));
      button_pending <= button_event || (button_pending && !(take_interrupt && button_selected));
      if (take_interrupt) begin
        mepc <= pc;
        mcause <= button_selected ? 32'h8000000b : 32'h80000007;
        previous_enable <= global_enable;
        global_enable <= 0;
      end else if (returning) begin
        global_enable <= previous_enable;
        previous_enable <= 1'b1;
      end else if (csr_write) begin
        case (address)
          MSTATUS: begin
            global_enable <= new_value[3];
            previous_enable <= new_value[7];
          end
          MIE: begin
            timer_enable <= new_value[7];
            button_enable <= new_value[11];
          end
          MTVEC: mtvec <= {new_value[31:2], 2'b00};
          MEPC: mepc <= {new_value[31:2], 2'b00};
          MCAUSE: mcause <= new_value;
          default: begin end
        endcase
      end
    end
  end
endmodule
