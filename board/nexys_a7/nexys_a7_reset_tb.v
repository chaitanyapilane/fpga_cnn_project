`timescale 1ns/1ps
// Regression for Vivado REQP-1839 fix: the board pushbutton reset must not
// propagate asynchronously into the result-buffer BRAM write controls.
// Exercises reset during active capture and a clean, complete restart.
// Run from board/nexys_a7/generated after generate_demo_rom.py.
module nexys_a7_reset_tb;
  reg clk = 0;
  reg resetn = 0;
  wire [3:0] led;
  wire tx;
  always #5 clk = ~clk;

  nexys_a7_cnn_demo #(.CLK_HZ(100000000), .UART_BAUD(12500000))
      dut(.CLK100MHZ(clk), .CPU_RESETN(resetn),
          .LED(led), .UART_RXD_OUT(tx));

  initial begin
    #1; // Avoid a time-zero race with register initialization in the DUT.
    // Power-on reset must be asserted even before the first clock.
    if (dut.rst !== 1'b1)
      $fatal(1, "Power-on reset not asserted");

    repeat (4) @(negedge clk);
    resetn = 1'b1;
    repeat (3) @(posedge clk);
    #1;
    if (dut.rst !== 1'b0)
      $fatal(1, "Internal reset did not release after 3 clocks");

    // Let real CNN results begin filling the per-tile BRAM.
    wait (dut.captured[0].written >= 9'd16);
    @(negedge clk);
    resetn = 1'b0;
    #1;
    if (dut.rst !== 1'b0)
      $fatal(1, "Internal reset changed asynchronously");

    // Assertion takes effect on the next rising clock, not on an async pin.
    @(posedge clk);
    #1;
    if (dut.rst !== 1'b1)
      $fatal(1, "Internal reset failed to assert synchronously");

    repeat (2) @(posedge clk);
    #1;
    if (dut.captured[0].written !== 9'd0 ||
        dut.captured[1].written !== 9'd0 ||
        dut.captured[2].written !== 9'd0 ||
        dut.captured[3].written !== 9'd0)
      $fatal(1, "Result-buffer write counters were not reset");

    // Internal reset stays high for three clock stages after release.
    @(negedge clk);
    resetn = 1'b1;
    @(posedge clk); #1;
    if (dut.rst !== 1'b1) $fatal(1, "Reset released too early (1)");
    @(posedge clk); #1;
    if (dut.rst !== 1'b1) $fatal(1, "Reset released too early (2)");
    @(posedge clk); #1;
    if (dut.rst !== 1'b0) $fatal(1, "Reset did not release (3)");

    // All four result BRAMs must refill without overflow or ROM exhaustion.
    wait (dut.full === 4'b1111);
    @(posedge clk);
    #1;
    if (dut.buffer_overflow !== 4'b0000 ||
        dut.rom_exhausted !== 4'b0000 ||
        led[2] !== 1'b1 || led[3] !== 1'b0)
      $fatal(1, "Post-reset CNN capture failed: LED=%b", led);
    $display("NEXYS RESET PASS: synchronous reset, clean mid-capture restart, all 1280 results captured");
    $finish;
  end

  initial begin
    #2000000;
    $fatal(1, "Nexys reset regression timed out");
  end
endmodule
