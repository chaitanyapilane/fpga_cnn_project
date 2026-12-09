// Signed MAC standalone regression: check each arithmetic update and reset.
module mac_tb;
  reg clk = 0, rst = 1;
  reg signed [7:0] a = 0, b = 0;
  wire signed [23:0] acc;
  integer expected = 0;
  integer checks = 0, i;
  mac dut(.clk(clk), .rst(rst), .a(a), .b(b), .acc(acc));
  always #5 clk = ~clk;

  always @(posedge clk) begin
    if (rst) expected = 0;
    else     expected = expected + $signed(a) * $signed(b);
    #1;
    if ($signed(acc) !== expected)
      $fatal(1, "MAC mismatch: got=%0d expected=%0d", $signed(acc), expected);
    checks = checks + 1;
  end

  initial begin
    repeat (3) @(negedge clk);
    rst = 0;
    for (i = 0; i < 64; i = i + 1) begin
      @(negedge clk);
      a = $random;
      b = $random;
    end
    @(negedge clk);
    rst = 1;
    repeat (2) @(negedge clk);
    if ($signed(acc) !== 0) $fatal(1, "MAC reset failed");
    $display("PASS: signed MAC arithmetic and reset (%0d checks)", checks);
    $finish;
  end
endmodule
