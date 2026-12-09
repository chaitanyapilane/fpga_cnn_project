// Directed regression: check the *exact* cycle when each network is released.
// One 1-beat output per network; with T=2, a tile is always available.
module multi_top_release_tb #(
  parameter ARR_A=0, ARR_B=1
);
  reg clk=0, rst=1;
  always #5 clk = ~clk;
  wire [1:0] m_job, res_valid;
  wire [27:0] m_addr;
  wire [23:0] res_tag;
  wire [63:0] res_val;
  reg [255:0] m_a=0, m_w=0;
  multi_top #(.T(2), .NA(1), .NB(1), .BA(1), .BB(1),
              .ARR_A(ARR_A), .ARR_B(ARR_B))
    dut (.clk(clk), .rst(rst), .m_job(m_job), .m_addr(m_addr),
         .m_a(m_a), .m_w(m_w), .res_valid(res_valid),
         .res_tag(res_tag), .res_val(res_val));

  integer grants_a=0, grants_b=0, tile_index;
  always @(posedge clk) if (!rst) begin
    for (tile_index=0; tile_index<2; tile_index=tile_index+1)
      if (dut.take[tile_index]) begin
        if (dut.tjob[tile_index] == 0) begin
          if (dut.now !== ARR_A)
            $fatal(1, "A assigned at cycle %0d, expected %0d", dut.now, ARR_A);
          grants_a=grants_a+1;
        end else begin
          if (dut.now !== ARR_B)
            $fatal(1, "B assigned at cycle %0d, expected %0d", dut.now, ARR_B);
          grants_b=grants_b+1;
        end
      end
  end
  initial begin
    repeat (3) @(negedge clk);
    rst=0;
    repeat ((ARR_A > ARR_B ? ARR_A : ARR_B) + 20) @(negedge clk);
    if (grants_a != 1 || grants_b != 1)
      $fatal(1, "Expected 1 grant per network, got %0d and %0d", grants_a, grants_b);
    $display("PASS: exact EDF release cycles A=%0d B=%0d", ARR_A, ARR_B);
    $finish;
  end
endmodule
