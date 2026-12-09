`timescale 1ns/1ps
// Hardware demo simulation: check exact EDF ROM request sequence, real
// MAC results for all 1280 outputs, capture FIFOs and UART framing.
// Run from board/nexys_a7/generated so the generated ROMs are discoverable.
module nexys_a7_demo_tb;
  reg clk = 0;
  reg resetn = 0;
  wire [3:0] led;
  wire tx;
  always #5 clk = ~clk;

  nexys_a7_cnn_demo #(.CLK_HZ(100000000), .UART_BAUD(12500000))
      dut(.CLK100MHZ(clk), .CPU_RESETN(resetn), .LED(led),
          .UART_RXD_OUT(tx));

  reg [14:0] trace0 [0:3711], trace1 [0:3711],
             trace2 [0:3711], trace3 [0:3711];
  reg [31:0] expA [0:1023], expB [0:255];
  reg seenA [0:1023], seenB [0:255];
  integer rp [0:3];
  integer cntA=0, cntB=0, errors=0, cyc=0, i, t, k;
  reg [11:0] tag;
  reg [31:0] val;
  reg [14:0] expected_trace;

  initial begin
    $readmemh("lane0_trace.mem",trace0);
    $readmemh("lane1_trace.mem",trace1);
    $readmemh("lane2_trace.mem",trace2);
    $readmemh("lane3_trace.mem",trace3);
    $readmemh("../../../tb/L1_exp.mem",expA);
    $readmemh("../../../tb/S2_exp.mem",expB);
    for (i=0;i<1024;i=i+1) seenA[i]=0;
    for (i=0;i<256;i=i+1) seenB[i]=0;
    for (i=0;i<4;i=i+1) rp[i]=0;
    repeat(4) @(negedge clk);
    resetn=1;
  end

  always @(posedge clk) if (!dut.rst) begin
    cyc = cyc + 1;
    for (t=0;t<4;t=t+1) begin
      if (dut.req[t]) begin
        case(t)
            0: expected_trace = trace0[rp[t]];
            1: expected_trace = trace1[rp[t]];
            2: expected_trace = trace2[rp[t]];
            default: expected_trace = trace3[rp[t]];
        endcase
        if (rp[t]>=3712 ||
            expected_trace !== {dut.job[t],dut.addr[t*14 +: 14]})
          $fatal(1,"BAD ROM trace lane=%0d read=%0d expected=%h actual=%h",
                 t,rp[t],expected_trace,{dut.job[t],dut.addr[t*14 +: 14]});
        rp[t] = rp[t] + 1;
      end
      if (dut.rv[t]) begin
        tag = dut.tags[t*12 +: 12];
        val = dut.vals[t*32 +: 32];
        if (!tag[11]) begin
            if (tag[10:0] >= 1024 || val !== expA[tag[9:0]] ||
                seenA[tag[9:0]]) begin
                errors=errors+1;
                if (errors < 8) $display("BAD LeNet idx=%0d val=%h",tag[10:0],val);
            end
            seenA[tag[9:0]]=1;
            cntA=cntA+1;
        end else begin
            if (tag[10:0] >= 256 || val !== expB[tag[7:0]] ||
                seenB[tag[7:0]]) begin
                errors=errors+1;
                if (errors < 8) $display("BAD SmallCNN idx=%0d val=%h",tag[10:0],val);
            end
            seenB[tag[7:0]]=1;
            cntB=cntB+1;
        end
      end
    end
    if (cyc > 100000) $fatal(1,"TIMEOUT: A=%0d B=%0d",cntA,cntB);
  end

  // Capture the 6-byte binary frame header at fast UART baud for CI.
  reg [7:0] rx_char;
  integer bitn, byte_num=0;
  reg uart_header_ok=0;
  task recv_uart_byte;
    begin
      @(negedge tx);
      repeat(4) @(posedge clk);
      if (tx !== 0) $fatal(1,"UART start bit invalid");
      for (bitn=0;bitn<8;bitn=bitn+1) begin
        repeat(8) @(posedge clk);
        rx_char[bitn]=tx;
      end
      repeat(8) @(posedge clk);
      if (tx !== 1) $fatal(1,"UART stop bit invalid");
    end
  endtask

  initial begin
    for (byte_num=0;byte_num<6;byte_num=byte_num+1) begin
      recv_uart_byte();
      case(byte_num)
        0: if(rx_char!=="C") $fatal(1,"Bad UART header byte 0");
        1: if(rx_char!=="N") $fatal(1,"Bad UART header byte 1");
        2: if(rx_char!=="N") $fatal(1,"Bad UART header byte 2");
        3: if(rx_char!=="A") $fatal(1,"Bad UART header byte 3");
        4: if(rx_char!=="7") $fatal(1,"Bad UART header byte 4");
        5: if(rx_char!==8'h0a) $fatal(1,"Bad UART header LF");
      endcase
    end
    uart_header_ok=1;
  end

  initial begin
    wait(cntA==1024 && cntB==256);
    repeat(1000) @(negedge clk);
    if (errors!=0) $fatal(1,"CNN arithmetic errors=%0d",errors);
    if (rp[0]!=3712 || rp[1]!=3712 || rp[2]!=3712 || rp[3]!=3712)
        $fatal(1,"Wrong ROM read count %0d %0d %0d %0d",rp[0],rp[1],rp[2],rp[3]);
    if (led[2] !== 1 || led[3] !== 0)
        $fatal(1,"Output capture failed. LED=%b",led);
    if(!uart_header_ok) $fatal(1,"UART header was not received");
    $display("NEXYS DEMO PASS: all 1280 real MAC outputs bit-exact; 4 ROM traces; BRAM capture; UART header");
    $finish;
  end
endmodule
