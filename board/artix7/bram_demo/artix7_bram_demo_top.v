// Board-neutral, standalone on-chip-memory demo of the corrected multi_top.
//
// A four-tile test executes FOUR real golden-vector LeNet L1 outputs (10 beats
// each) and FOUR SmallCNN S2 outputs (18 beats each). Both activation and
// weight vectors are initialized from the project's committed .mem datasets.
// Each tile gets independent synchronous block-ROM reads, matching the
// multi_top_tb memory latency. Results are checked on-chip against golden
// 32-bit expected values; only a few status pins leave the FPGA.
//
// This is a small proof-of-integration, not full LeNet/SmallCNN inference.
// No PACKAGE_PIN assignment is implied by this board-neutral module.
module artix7_bram_demo_top(
  input wire clk,
  input wire rst,
  output reg test_done,
  output reg test_pass,
  output reg test_fail,
  output wire [3:0] progress_a,
  output wire [3:0] progress_b
);
  localparam integer TILE_COUNT = 4;
  localparam integer OUTPUTS_A = 4;
  localparam integer OUTPUTS_B = 4;
  localparam integer BEATS_A = 10;
  localparam integer BEATS_B = 18;
  localparam integer B_OFFSET = OUTPUTS_A * BEATS_A; // 40 words
  localparam integer MEMORY_DEPTH = B_OFFSET + OUTPUTS_B*BEATS_B; // 112

  wire [TILE_COUNT-1:0] mem_job, res_valid;
  wire [TILE_COUNT*14-1:0] mem_addr;
  wire [TILE_COUNT*128-1:0] activation_data, weight_data;
  wire [TILE_COUNT*12-1:0] res_tag;
  wire [TILE_COUNT*32-1:0] res_value;

  multi_top #(
    .T(TILE_COUNT),
    .ARR_A(5), .ARR_B(0),
    .DL_A(500), .DL_B(500),
    .NA(OUTPUTS_A), .NB(OUTPUTS_B),
    .BA(BEATS_A), .BB(BEATS_B)
  ) accelerator (
    .clk(clk), .rst(rst),
    .m_job(mem_job), .m_addr(mem_addr),
    .m_a(activation_data), .m_w(weight_data),
    .res_valid(res_valid), .res_tag(res_tag), .res_val(res_value)
  );

  genvar g;
  generate
    for (g = 0; g < TILE_COUNT; g = g + 1) begin : ports
      wire [13:0] req_addr = mem_addr[g*14 +: 14];
      // Both networks share one combined ROM image; the SmallCNN
      // vectors occupy addresses [40,111], after the LeNet vectors.
      wire [6:0] physical_addr =
        mem_job[g] ? (7'd40 + req_addr[6:0]) : req_addr[6:0];

      rom128 #(
        .DEPTH(MEMORY_DEPTH),
        .INIT_FILE("board/artix7/bram_demo/mem/acts128.mem")
      ) activation_rom(
        .clk(clk), .address(physical_addr),
        .data(activation_data[g*128 +: 128])
      );
      rom128 #(
        .DEPTH(MEMORY_DEPTH),
        .INIT_FILE("board/artix7/bram_demo/mem/weights128.mem")
      ) weight_rom(
        .clk(clk), .address(physical_addr),
        .data(weight_data[g*128 +: 128])
      );
    end
  endgenerate

  reg [31:0] reference_a [0:OUTPUTS_A-1];
  reg [31:0] reference_b [0:OUTPUTS_B-1];
  initial begin
    $readmemh("board/artix7/bram_demo/mem/golden_lenet.mem", reference_a);
    $readmemh("board/artix7/bram_demo/mem/golden_smallcnn.mem", reference_b);
  end

  reg [3:0] seen_a = 0, seen_b = 0;
  reg [3:0] next_a, next_b;
  reg bad_result;
  reg [11:0] tag_value;
  reg [31:0] result_value;
  reg [10:0] result_index;
  integer t;

  assign progress_a = seen_a;
  assign progress_b = seen_b;

  // Combinational aggregation handles simultaneous outputs from different
  // tiles without dropping updates (nonblocking writes in a loop would).
  always @* begin
    next_a = seen_a;
    next_b = seen_b;
    bad_result = 1'b0;
    tag_value = 12'd0;
    result_value = 32'd0;
    result_index = 11'd0;
    for (t = 0; t < TILE_COUNT; t = t + 1) begin
      if (res_valid[t]) begin
        tag_value = res_tag[t*12 +: 12];
        result_value = res_value[t*32 +: 32];
        result_index = tag_value[10:0];
        if (result_index >= 4) begin
          bad_result = 1'b1;
        end else if (!tag_value[11]) begin
          if (next_a[result_index] || result_value !== reference_a[result_index])
            bad_result = 1'b1;
          next_a[result_index] = 1'b1;
        end else begin
          if (next_b[result_index] || result_value !== reference_b[result_index])
            bad_result = 1'b1;
          next_b[result_index] = 1'b1;
        end
      end
    end
  end

  reg [15:0] cycles = 16'd0;
  always @(posedge clk) begin
    if (rst) begin
      seen_a <= 4'b0;
      seen_b <= 4'b0;
      cycles <= 16'd0;
      test_done <= 1'b0;
      test_pass <= 1'b0;
      test_fail <= 1'b0;
    end else if (!test_done) begin
      seen_a <= next_a;
      seen_b <= next_b;
      cycles <= cycles + 1'b1;
      if (bad_result) begin
        test_done <= 1'b1;
        test_fail <= 1'b1;
      end else if (next_a == 4'hf && next_b == 4'hf) begin
        test_done <= 1'b1;
        test_pass <= 1'b1;
      end else if (cycles > 16'd2000) begin
        test_done <= 1'b1;
        test_fail <= 1'b1;
      end
    end
  end
endmodule
