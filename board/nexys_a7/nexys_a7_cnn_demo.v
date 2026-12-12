// Nexys A7-100T / Nexys 4 DDR finite CNN hardware demonstration.
//
// Preserves the verified multi_top EDF + four signed INT8 compute tiles.
// Four banked synchronous on-chip operand ROMs hold REAL quantized layer
// activation/weight beats generated from tb/L1_* and tb/S2_* datasets.
// Each output is written into a tile-local block RAM, then sent over 8N1
// UART to the host: "CNNA7\n", 1280 records of 6 bytes each, "END!\n".
// Record format = little-endian 12-bit tag in 16 bits + signed INT32 value.
// The host validates every output against the original golden vectors.
// Not a general-purpose CNN inference program or arbitrary-weight loader.
//
// Compiled with generated/demo_rom_lanes.v (run generate_demo_rom.py).
module nexys_a7_cnn_demo #(
    parameter integer CLK_HZ = 100000000,
    parameter integer UART_BAUD = 115200,
    parameter integer TIMEOUT_CYCLES = 100000
)(
    input CLK100MHZ,
    input CPU_RESETN,
    output [3:0] LED,
    output UART_RXD_OUT
);
    // The pushbutton reset is asynchronous to CLK100MHZ. Sample assertion
    // synchronously and delay release through three clocked stages.
    // Using a synchronously reset pipeline prevents an async-reset flop
    // from controlling the captured[*].results BRAM write enables
    // (Vivado REQP-1839). CLK100MHZ must be running to assert reset.
    reg [2:0] rst_pipe = 3'b111;
    always @(posedge CLK100MHZ) begin
        if (!CPU_RESETN) rst_pipe <= 3'b111;
        else rst_pipe <= {rst_pipe[1:0], 1'b0};
    end
    wire rst = rst_pipe[2];
    wire clk = CLK100MHZ;

    wire [3:0] req, job, rv;
    wire [55:0] addr;
    wire [511:0] a, w;
    wire [47:0] tags;
    wire [127:0] vals;

    multi_top u_cnn(
        .clk(clk), .rst(rst), .m_req(req), .m_job(job), .m_addr(addr),
        .m_a(a), .m_w(w), .res_valid(rv), .res_tag(tags), .res_val(vals)
    );

    wire [3:0] rom_exhausted;
    genvar i;
    generate
      for (i=0; i<4; i=i+1) begin: stream_check
        // Per-tile operand sequencing is generated from the same immutable
        // EDF scheduling configuration used by the reference testbench.
        // The m_job/m_addr outputs are checked against a separate trace in TB.
      end
    endgenerate

    demo_rom_lane_0 u_rom0(
        .clk(clk), .rst(rst), .req(req[0]),
        .a(a[0 +: 128]), .w(w[0 +: 128]), .exhausted(rom_exhausted[0]));
    demo_rom_lane_1 u_rom1(
        .clk(clk), .rst(rst), .req(req[1]),
        .a(a[128 +: 128]), .w(w[128 +: 128]), .exhausted(rom_exhausted[1]));
    demo_rom_lane_2 u_rom2(
        .clk(clk), .rst(rst), .req(req[2]),
        .a(a[256 +: 128]), .w(w[256 +: 128]), .exhausted(rom_exhausted[2]));
    demo_rom_lane_3 u_rom3(
        .clk(clk), .rst(rst), .req(req[3]),
        .a(a[384 +: 128]), .w(w[384 +: 128]), .exhausted(rom_exhausted[3]));

    // 320 output records per tile = 256 LeNet L1 + 64 SmallCNN S2.
    // Tile-local FIFOs avoid impossible 4-write-port memories.
    wire [3:0] full;
    wire [3:0] buffer_overflow;
    wire [175:0] read_packets;
    reg [8:0] read_idx;
    genvar t;
    generate for (t=0; t<4; t=t+1) begin: captured
        (* ram_style = "block" *) reg [43:0] results [0:319];
        reg [8:0] written;
        reg [43:0] read_q;
        reg overflow;
        always @(posedge clk) begin
            if (rst) begin
                written <= 0;
                overflow <= 0;
            end else if (rv[t]) begin
                if (written < 320) begin
                    results[written] <= {tags[t*12 +: 12], vals[t*32 +: 32]};
                    written <= written + 1'b1;
                end else overflow <= 1;
            end
            // Read data only after capture; synchronous BRAM-friendly port.
            read_q <= results[read_idx];
        end
        assign read_packets[t*44 +: 44] = read_q;
        assign full[t] = written == 320;
        assign buffer_overflow[t] = overflow;
    end endgenerate

    reg [16:0] elapsed;
    reg timeout;
    always @(posedge clk) begin
        if (rst) begin elapsed <= 0; timeout <= 0; end
        else if (!( &full )) begin
            if (elapsed >= TIMEOUT_CYCLES-1) timeout <= 1;
            else elapsed <= elapsed + 1'b1;
        end
    end

    // Byte-stream UART transmitter.
    reg tx_start;
    reg [7:0] tx_data;
    wire tx_busy;
    uart_8n1_tx #(.CLKS_PER_BIT(CLK_HZ/UART_BAUD)) uart (
        .clk(clk), .rst(rst), .start(tx_start), .data(tx_data),
        .busy(tx_busy), .tx(UART_RXD_OUT)
    );

    localparam [2:0] WAIT=0, HEADER=1, RECORDS=2, FOOTER=3,
                     COMPLETE=4, FAILED=5;
    reg [2:0] state;
    reg [2:0] hpos, bpos, fpos;
    reg [1:0] read_lane;
    wire [43:0] packet = read_packets[read_lane*44 +: 44];

    function [7:0] record_byte(input [43:0] rec, input [2:0] n);
        begin
            case(n)
                0: record_byte = rec[39:32];
                1: record_byte = {4'b0000,rec[43:40]};
                2: record_byte = rec[7:0];
                3: record_byte = rec[15:8];
                4: record_byte = rec[23:16];
                default: record_byte = rec[31:24];
            endcase
        end
    endfunction

    always @(posedge clk) begin
        if (rst) begin
            tx_start <= 0; tx_data <= 8'h00; state <= WAIT;
            hpos <= 0; fpos <= 0; bpos <= 0;
            read_lane <= 0; read_idx <= 0;
        end else begin
            tx_start <= 0;
            if (state == WAIT) begin
                if (|buffer_overflow || |rom_exhausted || timeout)
                    state <= FAILED;
                else if (&full)
                    state <= HEADER;
            end else if (!tx_busy && !tx_start) begin
                case(state)
                    HEADER: begin
                        tx_start <= 1;
                        case(hpos)
                            0: tx_data <= "C";
                            1: tx_data <= "N";
                            2: tx_data <= "N";
                            3: tx_data <= "A";
                            4: tx_data <= "7";
                            default: tx_data <= 8'h0a;
                        endcase
                        if (hpos == 5) state <= RECORDS;
                        else hpos <= hpos + 1'b1;
                    end
                    RECORDS: begin
                        tx_start <= 1;
                        tx_data <= record_byte(packet, bpos);
                        if (bpos == 5) begin
                            bpos <= 0;
                            if (read_idx == 319) begin
                                read_idx <= 0;
                                if (read_lane == 3) state <= FOOTER;
                                else read_lane <= read_lane + 1'b1;
                            end else read_idx <= read_idx + 1'b1;
                        end else bpos <= bpos + 1'b1;
                    end
                    FOOTER: begin
                        tx_start <= 1;
                        case(fpos)
                            0: tx_data <= "E";
                            1: tx_data <= "N";
                            2: tx_data <= "D";
                            3: tx_data <= "!";
                            default: tx_data <= 8'h0a;
                        endcase
                        if (fpos == 4) state <= COMPLETE;
                        else fpos <= fpos + 1'b1;
                    end
                    FAILED: begin
                        // A short distinctive error marker, no false PASS.
                        tx_start <= 1;
                        tx_data <= "!";
                        state <= COMPLETE;
                    end
                    default: ;
                endcase
            end
        end
    end

    reg [26:0] heartbeat;
    always @(posedge clk) if (rst) heartbeat <= 0;
                            else heartbeat <= heartbeat + 1'b1;

    // LED[2] means ALL 1280 output packets were captured (not 'bit exact').
    // The host application performs bit-exact verification, independently.
    assign LED[0] = heartbeat[26];
    assign LED[1] = state == RECORDS || state == HEADER || state == FOOTER;
    assign LED[2] = &full;
    assign LED[3] = (|buffer_overflow) || (|rom_exhausted) || timeout;

endmodule

module uart_8n1_tx #(parameter integer CLKS_PER_BIT=868)(
    input clk, input rst,
    input start, input [7:0] data,
    output reg busy,
    output reg tx
);
    reg [15:0] div_count;
    reg [3:0] bit_index;
    reg [9:0] shift;
    always @(posedge clk) begin
        if (rst) begin
            div_count <= 0; bit_index <= 0;
            shift <= 10'h3ff; busy <= 0; tx <= 1;
        end else if (!busy) begin
            tx <= 1;
            if (start) begin
                shift <= {1'b1, data, 1'b0};
                div_count <= 0; bit_index <= 0;
                tx <= 0; busy <= 1;
            end
        end else begin
            if (div_count == CLKS_PER_BIT-1) begin
                div_count <= 0;
                if (bit_index == 9) begin
                    busy <= 0;
                    tx <= 1;
                end else begin
                    bit_index <= bit_index + 1'b1;
                    tx <= shift[bit_index + 1'b1];
                end
            end else div_count <= div_count + 1'b1;
        end
    end
endmodule
