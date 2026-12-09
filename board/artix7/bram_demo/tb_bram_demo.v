// Hardware-wrapper regression using the same signed INT8 golden references
// as the core's reference testbenches. Run from the repository root.
module tb_bram_demo;
  reg clk = 0;
  reg rst = 1;
  always #5 clk = ~clk;

  wire test_done, test_pass, test_fail;
  wire [3:0] progress_a, progress_b;
  artix7_bram_demo_top dut (
    .clk(clk), .rst(rst),
    .test_done(test_done), .test_pass(test_pass), .test_fail(test_fail),
    .progress_a(progress_a), .progress_b(progress_b)
  );
  integer tick;
  initial begin
    repeat (5) @(negedge clk);
    rst = 0;
    for (tick = 0; tick < 300; tick = tick + 1) begin
      @(negedge clk);
      if (test_fail)
        $fatal(1, "BRAM self-test FAILED at cycle=%0d A=%b B=%b",
          tick, progress_a, progress_b);
      if (test_done) begin
        if (!test_pass || progress_a !== 4'hf || progress_b !== 4'hf)
          $fatal(1, "Incomplete BRAM self-test");
        $display("PASS: BRAM-backed 4-tile accelerator, all 8 golden outputs correct in %0d cycles", tick);
        $finish;
      end
    end
    $fatal(1, "BRAM self-test timed out: A=%b B=%b", progress_a, progress_b);
  end
endmodule
