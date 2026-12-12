// Signed INT8 dot-product tile with six-cycle pipeline for the 16-MAC board.
//
// The board uses N=16. DSP input operand registers (A/B) are followed by
// multiplier and product registers. Vivado can infer DSP48E1 AREG/BREG,
// MREG, and PREG instead of issuing DPIP-1 for unregistered DSP inputs.
// The registered reduction and accumulator are forced into slice logic;
// this avoids consuming unpipelined DSP48E1s for add-only tree stages.
//
// Original interface and N=16 result latency are unchanged: 6 clocks,
// one beat per clock; first/last/valid travel with the matching operands.
// Other N values retain the original generic registered reduction tree.
// Verify DSP packing and DRC on the *new* routed Vivado implementation.
module tile #(parameter N = 16)(
  input clk, rst,
  input in_valid, in_first, in_last,
  input [N*8-1:0] a,
  input [N*8-1:0] w,
  output reg out_valid,
  output reg signed [31:0] out_sum
);
  generate
    if (N == 16) begin: pipelined_mac16
      // Cycles 1-3: registered signed INT8 operands, DSP multiply, result.
      wire signed [15:0] product [0:15];
      genvar lane;
      for (lane = 0; lane < 16; lane = lane + 1) begin: products
        reg signed [7:0] a_q, w_q;
        (* use_dsp = "yes" *) reg signed [15:0] mult_q;
        reg signed [15:0] product_q;

        always @(posedge clk) begin
          a_q <= $signed(a[8*lane +: 8]);
          w_q <= $signed(w[8*lane +: 8]);
          mult_q <= a_q * w_q;
          product_q <= mult_q;
        end
        assign product[lane] = product_q;
      end

      // Cycle 4: two balanced addition levels; mapping stays in fabric.
      (* use_dsp = "no" *) wire signed [16:0] pair_sum [0:7];
      (* use_dsp = "no" *) reg signed [17:0] group_sum [0:3];
      genvar p, g;
      for (p = 0; p < 8; p = p + 1) begin: pairs
        assign pair_sum[p] = product[2*p] + product[2*p+1];
      end
      for (g = 0; g < 4; g = g + 1) begin: groups
        always @(posedge clk)
          group_sum[g] <= pair_sum[2*g] + pair_sum[2*g+1];
      end

      // Cycle 5: reduce four groups; do not infer add-only DSP48E1s.
      (* use_dsp = "no" *) wire signed [18:0] lower_sum =
          group_sum[0] + group_sum[1];
      (* use_dsp = "no" *) wire signed [18:0] upper_sum =
          group_sum[2] + group_sum[3];
      (* use_dsp = "no" *) reg signed [19:0] beat_sum;
      always @(posedge clk)
        beat_sum <= lower_sum + upper_sum;

      // Control metadata advances through five stages with the beat.
      reg [4:0] valid_pipe, first_pipe, last_pipe;
      always @(posedge clk) begin
        if (rst) begin
          valid_pipe <= 5'b0;
          first_pipe <= 5'b0;
          last_pipe  <= 5'b0;
        end else begin
          valid_pipe <= {valid_pipe[3:0], in_valid};
          first_pipe <= {first_pipe[3:0], in_first};
          last_pipe  <= {last_pipe[3:0], in_last};
        end
      end

      // Cycle 6: accumulate; the last beat outputs the updated sum.
      (* use_dsp = "no" *) reg signed [31:0] acc;
      (* use_dsp = "no" *) wire signed [31:0] next_acc =
          (first_pipe[4] ? 32'sd0 : acc) + $signed(beat_sum);
      always @(posedge clk) begin
        if (rst) begin
          acc <= 0;
          out_sum <= 0;
          out_valid <= 1'b0;
        end else begin
          out_valid <= 1'b0;
          if (valid_pipe[4]) begin
            acc <= next_acc;
            if (last_pipe[4]) begin
              out_sum <= next_acc;
              out_valid <= 1'b1;
            end
          end
        end
      end
    end else begin: generic_tile
      // Preserve previous behaviour for non-16-wide parameterizations.
      localparam integer LEVELS = (N > 1) ? $clog2(N) : 1;
      localparam integer LEAVES = (1 << LEVELS);
      localparam integer RED_W = 16 + LEVELS;
      (* use_dsp = "yes" *) reg signed [15:0] product [0:N-1];
      genvar i;
      for (i = 0; i < N; i = i + 1) begin: products
        always @(posedge clk)
          product[i] <= $signed(a[i*8 +: 8]) * $signed(w[i*8 +: 8]);
      end

      reg signed [RED_W-1:0] partial_sum [1:LEAVES-1];
      genvar k;
      for (k = 1; k < LEAVES; k = k + 1) begin: reduction
        if (2*k < LEAVES) begin: internal
          always @(posedge clk)
            partial_sum[k] <= partial_sum[2*k] + partial_sum[2*k+1];
        end else if (2*k+1-LEAVES < N) begin: pair
          always @(posedge clk)
            partial_sum[k] <= $signed(product[2*k-LEAVES]) +
                              $signed(product[2*k+1-LEAVES]);
        end else if (2*k-LEAVES < N) begin: single
          always @(posedge clk)
            partial_sum[k] <= $signed(product[2*k-LEAVES]);
        end else begin: padding
          always @(posedge clk)
            partial_sum[k] <= {RED_W{1'b0}};
        end
      end

      reg [LEVELS:0] valid_pipe, first_pipe, last_pipe;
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

      reg signed [31:0] acc;
      wire signed [31:0] next_acc =
          (first_pipe[LEVELS] ? 32'sd0 : acc) +
          $signed(partial_sum[1]);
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
    end
  endgenerate
endmodule
