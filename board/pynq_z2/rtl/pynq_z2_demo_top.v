// PYNQ-Z2 board demonstration: representative LeNet L1 and SmallCNN S2 INT8 outputs.
// Four tile ports are supplied by replicated, synchronous, initialized on-chip ROMs.
// This is a layer-level hardware validation; it is NOT full-network inference.
module pynq_z2_demo_top #(
  parameter SPLIT = 0,
  parameter NA = 8, BA = 10, NB = 8, BB = 18,
  parameter ARR_A = 0, ARR_B = 0, DL_A = 38, DL_B = 110
)(
  input wire clk125,
  input wire btn_reset,
  output wire [3:0] led
);
  // Physical implementation runs the compute logic at 100 MHz using the
  // 125-MHz PL oscillator. The behavioral simulation bypasses the MMCM.
  wire clk_core;
  wire mmcm_locked;
`ifdef SYNTHESIS
  wire mmcm_clk, mmcm_fb_raw, mmcm_fb;
  MMCME2_BASE #(
    .CLKIN1_PERIOD(8.0), .CLKFBOUT_MULT_F(8.0),
    .DIVCLK_DIVIDE(1), .CLKOUT0_DIVIDE_F(10.0),
    .CLKOUT0_DUTY_CYCLE(0.5), .CLKOUT0_PHASE(0.0),
    .CLKFBOUT_PHASE(0.0)
  ) clock_mgr (
    .CLKIN1(clk125), .CLKFBIN(mmcm_fb), .RST(btn_reset),
    .PWRDWN(1'b0), .CLKFBOUT(mmcm_fb_raw),
    .CLKOUT0(mmcm_clk), .LOCKED(mmcm_locked)
  );
  BUFG feedback_buf (.I(mmcm_fb_raw), .O(mmcm_fb));
  BUFG core_buf (.I(mmcm_clk), .O(clk_core));
`else
  assign clk_core = clk125;
  assign mmcm_locked = 1'b1;
`endif

  // Synchronize the active-high reset and keep reset asserted until lock.
  (* ASYNC_REG = "TRUE" *) reg [2:0] reset_sync = 3'b111;
  always @(posedge clk_core)
    reset_sync <= {reset_sync[1:0], btn_reset || !mmcm_locked};
  wire rst = reset_sync[2];

  reg [25:0] heartbeat = 0;
  always @(posedge clk_core)
    if (rst) heartbeat <= 0;
    else heartbeat <= heartbeat + 1'b1;

  wire [3:0] m_job, res_valid;
  wire [55:0] m_addr;
  wire [511:0] m_a, m_w;
  wire [47:0] res_tag;
  wire [127:0] res_val;

  multi_top #(
    .T(4), .SPLIT(SPLIT), .NA(NA), .BA(BA), .NB(NB), .BB(BB),
    .ARR_A(ARR_A), .ARR_B(ARR_B), .DL_A(DL_A), .DL_B(DL_B)
  ) accelerator (
    .clk(clk_core), .rst(rst), .m_job(m_job), .m_addr(m_addr),
    .m_a(m_a), .m_w(m_w), .res_valid(res_valid),
    .res_tag(res_tag), .res_val(res_val)
  );

  // One synchronous ROM reader per tile. The replicated ROMs provide the
  // independent read ports needed by the current multi_top interface.
  genvar g;
  generate for (g=0; g<4; g=g+1) begin: memory_port
    reg [127:0] lenet_a [0:NA*BA-1];
    reg [127:0] lenet_w [0:NA*BA-1];
    reg [127:0] small_a [0:NB*BB-1];
    reg [127:0] small_w [0:NB*BB-1];
    initial begin
      $readmemh("L1_a_demo.mem", lenet_a);
      $readmemh("L1_w_demo.mem", lenet_w);
      $readmemh("S2_a_demo.mem", small_a);
      $readmemh("S2_w_demo.mem", small_w);
    end

    wire [13:0] addr = m_addr[g*14 +: 14];
    reg [127:0] rd_a, rd_w;
    always @(posedge clk_core) begin
      if (m_job[g]) begin
        rd_a <= (addr < NB*BB) ? small_a[addr] : 128'b0;
        rd_w <= (addr < NB*BB) ? small_w[addr] : 128'b0;
      end else begin
        rd_a <= (addr < NA*BA) ? lenet_a[addr] : 128'b0;
        rd_w <= (addr < NA*BA) ? lenet_w[addr] : 128'b0;
      end
    end
    assign m_a[g*128 +: 128] = rd_a;
    assign m_w[g*128 +: 128] = rd_w;
  end endgenerate

  reg [31:0] expected_a [0:NA-1];
  reg [31:0] expected_b [0:NB-1];
  initial begin
    $readmemh("L1_exp_demo.mem", expected_a);
    $readmemh("S2_exp_demo.mem", expected_b);
  end

  // Named debug registers are available to mark as Vivado ILA probes.
  (* mark_debug = "true" *) reg [31:0] dbg_cycle = 0;
  (* mark_debug = "true" *) reg [31:0] dbg_makespan = 0;
  (* mark_debug = "true" *) reg [31:0] dbg_lenet_latency = 0;
  (* mark_debug = "true" *) reg [31:0] dbg_smallcnn_latency = 0;
  (* mark_debug = "true" *) reg [7:0] dbg_lenet_count = 0;
  (* mark_debug = "true" *) reg [7:0] dbg_smallcnn_count = 0;
  (* mark_debug = "true" *) reg dbg_done = 0;
  (* mark_debug = "true" *) reg dbg_pass = 0;
  (* mark_debug = "true" *) reg dbg_error = 0;
  (* mark_debug = "true" *) reg dbg_lenet_deadline_missed = 0;
  (* mark_debug = "true" *) reg dbg_smallcnn_deadline_missed = 0;

  reg [NA-1:0] seen_a = 0;
  reg [NB-1:0] seen_b = 0;
  reg [NA-1:0] seen_a_next;
  reg [NB-1:0] seen_b_next;
  reg [7:0] count_a_next, count_b_next;
  reg error_next;
  integer t;
  reg [11:0] tag_value;
  reg [10:0] result_index;
  reg [31:0] result_value;

  // Aggregate up to four output completions in the same clock cycle.
  always @* begin
    seen_a_next = seen_a;
    seen_b_next = seen_b;
    count_a_next = dbg_lenet_count;
    count_b_next = dbg_smallcnn_count;
    error_next = dbg_error;
    tag_value = 0;
    result_index = 0;
    result_value = 0;
    for (t=0; t<4; t=t+1) begin
      if (res_valid[t] && !dbg_done) begin
        tag_value = res_tag[t*12 +: 12];
        result_index = tag_value[10:0];
        result_value = res_val[t*32 +: 32];
        if (tag_value[11]) begin
          if (result_index >= NB) error_next = 1'b1;
          else if (seen_b_next[result_index] ||
                   result_value != expected_b[result_index])
            error_next = 1'b1;
          else begin
            seen_b_next[result_index] = 1'b1;
            count_b_next = count_b_next + 1'b1;
          end
        end else begin
          if (result_index >= NA) error_next = 1'b1;
          else if (seen_a_next[result_index] ||
                   result_value != expected_a[result_index])
            error_next = 1'b1;
          else begin
            seen_a_next[result_index] = 1'b1;
            count_a_next = count_a_next + 1'b1;
          end
        end
      end
    end
  end

  wire finish_a = (count_a_next == NA) && (dbg_lenet_count != NA);
  wire finish_b = (count_b_next == NB) && (dbg_smallcnn_count != NB);
  wire missed_a_next = dbg_lenet_deadline_missed ||
                       (finish_a && (dbg_cycle - ARR_A > DL_A));
  wire missed_b_next = dbg_smallcnn_deadline_missed ||
                       (finish_b && (dbg_cycle - ARR_B > DL_B));

  always @(posedge clk_core) begin
    if (rst) begin
      dbg_cycle <= 0;
      dbg_makespan <= 0;
      dbg_lenet_latency <= 0;
      dbg_smallcnn_latency <= 0;
      dbg_lenet_count <= 0;
      dbg_smallcnn_count <= 0;
      dbg_done <= 0;
      dbg_pass <= 0;
      dbg_error <= 0;
      dbg_lenet_deadline_missed <= 0;
      dbg_smallcnn_deadline_missed <= 0;
      seen_a <= 0;
      seen_b <= 0;
    end else if (!dbg_done) begin
      dbg_cycle <= dbg_cycle + 1'b1;
      seen_a <= seen_a_next;
      seen_b <= seen_b_next;
      dbg_lenet_count <= count_a_next;
      dbg_smallcnn_count <= count_b_next;
      dbg_error <= error_next;
      if (finish_a) begin
        dbg_lenet_latency <= dbg_cycle - ARR_A;
        dbg_lenet_deadline_missed <= missed_a_next;
      end
      if (finish_b) begin
        dbg_smallcnn_latency <= dbg_cycle - ARR_B;
        dbg_smallcnn_deadline_missed <= missed_b_next;
      end
      if (count_a_next == NA && count_b_next == NB) begin
        dbg_done <= 1'b1;
        dbg_makespan <= dbg_cycle;
        dbg_pass <= !(error_next || missed_a_next || missed_b_next);
      end else if (dbg_cycle == 32'd50000) begin
        dbg_done <= 1'b1;
        dbg_makespan <= dbg_cycle;
        dbg_error <= 1'b1;
        dbg_pass <= 1'b0;
      end
    end
  end

  // LD0 heartbeat, LD1 running, LD2 passed, LD3 failed/deadline missed.
  assign led[0] = heartbeat[25];
  assign led[1] = !rst && !dbg_done;
  assign led[2] = dbg_done && dbg_pass;
  assign led[3] = dbg_done && !dbg_pass;
endmodule
