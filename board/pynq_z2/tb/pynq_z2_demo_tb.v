// Hardware wrapper simulation: run from board/pynq_z2/data for $readmemh.
`timescale 1ns/1ps
module pynq_z2_demo_tb;
  parameter SPLIT = 0;
  reg clk = 0;
  reg btn_reset = 1;
  wire [3:0] led;
  pynq_z2_demo_top #(.SPLIT(SPLIT)) dut (
    .clk125(clk), .btn_reset(btn_reset), .led(led)
  );
  always #4 clk = ~clk; // 125 MHz
  integer n;
  initial begin
    repeat (7) @(negedge clk);
    btn_reset = 0;
    for (n=0; n<1000 && !dut.dbg_done; n=n+1) @(negedge clk);
    $display("SPLIT=%0d LeNet=%0d/8 latency=%0d deadline_missed=%0d",
             SPLIT, dut.dbg_lenet_count, dut.dbg_lenet_latency,
             dut.dbg_lenet_deadline_missed);
    $display("SmallCNN=%0d/8 latency=%0d deadline_missed=%0d",
             dut.dbg_smallcnn_count, dut.dbg_smallcnn_latency,
             dut.dbg_smallcnn_deadline_missed);
    $display("done=%0d pass=%0d errors=%0d makespan=%0d LEDs=%b",
             dut.dbg_done, dut.dbg_pass, dut.dbg_error,
             dut.dbg_makespan, led);
    if (!dut.dbg_done || dut.dbg_error ||
        dut.dbg_lenet_count != 8 || dut.dbg_smallcnn_count != 8)
      $fatal(1, "RTL or output checker FAILED");
    if (SPLIT == 0 && !dut.dbg_pass)
      $fatal(1, "Expected EDF to pass both deadlines");
    $display("PASS: all 16 sample results are bit-exact");
    $finish;
  end
endmodule
