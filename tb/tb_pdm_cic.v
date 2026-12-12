`timescale 1ns/1ps
module tb_pdm_cic;
  reg clk = 0, reset = 1, consume = 0;
  reg left_data = 0, right_data = 0;
  wire left_clk, right_clk, left_ready, right_ready;
  wire signed [19:0] left_sample, right_sample;
  reg bits [0:1023];
  integer i;

  pdm_cic left(.clk(clk), .reset(reset), .pdm_data(left_data), .consume(consume),
               .pdm_clk(left_clk), .sample(left_sample), .ready(left_ready));
  pdm_cic #(.RIGHT_CHANNEL(1)) right(
    .clk(clk), .reset(reset), .pdm_data(right_data), .consume(consume),
    .pdm_clk(right_clk), .sample(right_sample), .ready(right_ready)
  );
  always #5 clk = !clk;

  initial begin
    $readmemb("build/pdm-stimulus.bin", bits);
    repeat (2) @(negedge clk);
    reset = 0;
    for (i = 0; i < 1024; i = i + 1) begin
      left_data = bits[i];
      right_data = !bits[i]; // Outside its valid half-cycle.
      repeat (5) @(negedge clk);
      if (!left_clk || !right_clk)
        $fatal(1, "PDM high phase must start after five clocks");
      left_data = !bits[i];
      right_data = bits[i];
      repeat (5) @(negedge clk);
      if (left_clk || right_clk)
        $fatal(1, "PDM low phase must start after five clocks");
      if ((i + 1) % 64 == 0) begin
        if (!left_ready || !right_ready || left_sample !== right_sample)
          $fatal(1, "CIC loss or channel phase mismatch at bit %0d", i);
        if (i == 383 && left_sample !== 0)
          $fatal(1, "Alternating PDM must settle to zero");
        if (i == 639 && left_sample !== 20'sd262144)
          $fatal(1, "Incorrect CIC positive gain: %d", left_sample);
        if (i == 1023 && left_sample !== -20'sd262144)
          $fatal(1, "Incorrect CIC negative gain: %d", left_sample);
        consume = 1;
      end else if (consume) begin
        if (left_ready || right_ready)
          $fatal(1, "Reading did not clear sample ready");
        consume = 0;
      end
    end
    $display("PASS PDM CIC");
    $finish;
  end
endmodule
