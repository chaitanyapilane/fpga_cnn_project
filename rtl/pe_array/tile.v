// Registered pipelined signed-INT8 dot-product tile.
//
// 16 products are reduced through registered binary-tree levels rather than
// one large combinational network. Input throughput remains one beat/clock.
// Pipeline latency for N=16: 1 multiplier + 4 reduction + 1 accumulator clocks.
// in_valid, in_first and in_last remain exactly aligned to the data.
// The 100 MHz Artix-7 requirement must be reverified in Vivado after routing.
module tile #(parameter N = 16)(
  input clk, rst,
  input in_valid, in_first, in_last,
  input [N*8-1:0] a,
  input [N*8-1:0] w,
  output reg out_valid,
  output reg signed [31:0] out_sum
);
  // Keep at least one tree level so N=1 is also supported.
  localparam integer LEVELS = (N > 1) ? $clog2(N) : 1;
  localparam integer LEAVES = (1 << LEVELS);
  localparam integer RED_W = 16 + LEVELS;

  // Stage 1: independent signed 8x8 products.
  // Ask Vivado to map the signed multiplies to DSP48E1 rather than LUTs.
  // Actual inferred DSP count must be verified in the Vivado utilization report.
  (* use_dsp = "yes" *) reg signed [15:0] p [0:N-1];
  genvar i;
  generate for (i = 0; i < N; i = i + 1) begin: products
    always @(posedge clk)
      p[i] <= $signed(a[i*8 +: 8]) * $signed(w[i*8 +: 8]);
  end endgenerate

  // Stages 2..(LEVELS+1): one registered addition level per cycle.
  // A binary heap indexes the root at 1; the leaves are registered
  // products p[0..N-1] with zero-padding to the next power of two.
  // This prevents synthesis from collapsing the four levels of reduction
  // into one 34-level combinational p_reg -> sum_reg path.
  reg signed [RED_W-1:0] partial_sum [1:LEAVES-1];
  genvar k;
  generate for (k = 1; k < LEAVES; k = k + 1) begin: reduction
    if (2*k < LEAVES) begin: internal
      always @(posedge clk)
        partial_sum[k] <= partial_sum[2*k] + partial_sum[2*k+1];
    end else if (2*k+1-LEAVES < N) begin: pair
      always @(posedge clk)
        partial_sum[k] <= $signed(p[2*k-LEAVES]) +
                          $signed(p[2*k+1-LEAVES]);
    end else if (2*k-LEAVES < N) begin: single
      always @(posedge clk)
        partial_sum[k] <= $signed(p[2*k-LEAVES]);
    end else begin: padding
      always @(posedge clk)
        partial_sum[k] <= {RED_W{1'b0}};
    end
  end endgenerate

  wire signed [RED_W-1:0] pipelined_sum_root = partial_sum[1];

  // Shift beat metadata through the exact same number of registered stages.
  reg [LEVELS:0] valid_pipe;
  reg [LEVELS:0] first_pipe;
  reg [LEVELS:0] last_pipe;
  always @(posedge clk) begin
    if (rst) begin
      valid_pipe <= 0;
      first_pipe <= 0;
      last_pipe <= 0;
    end else begin
      valid_pipe <= (valid_pipe << 1) | in_valid;
      first_pipe <= (first_pipe << 1) | in_first;
      last_pipe <= (last_pipe << 1) | in_last;
    end
  end

  // Final registered accumulation. A new result starts with zero; the last
  // beat emits the just-updated accumulation, never the previous beat.
  reg signed [31:0] acc;
  wire signed [31:0] next_acc =
      (first_pipe[LEVELS] ? 32'sd0 : acc) + $signed(pipelined_sum_root);
  always @(posedge clk) begin
    if (rst) begin
      acc <= 0;
      out_sum <= 0;
      out_valid <= 1'b0;
    end else begin
      out_valid <= 1'b0;
      if (valid_pipe[LEVELS]) begin
        acc <= next_acc;
        if (last_pipe[LEVELS]) begin
          out_sum <= next_acc;
          out_valid <= 1'b1;
        end
      end
    end
  end
endmodule
