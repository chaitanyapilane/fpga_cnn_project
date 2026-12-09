`timescale 1ns/1ps
// End-to-end UART verification: transmit the ENTIRE 1280-result raw byte
// stream through the synthesized-style UART RTL and capture as a file.
// Python verify_uart.py verifies all bytes against golden vectors.
module nexys_a7_uart_full_tb;
  reg clk=0, resetn=0;
  wire [3:0] led;
  wire tx;
  always #5 clk=~clk;
  // Fast sim baud (8 clocks per UART bit); hardware default remains 115200.
  nexys_a7_cnn_demo #(.CLK_HZ(100000000),.UART_BAUD(12500000))
      dut(.CLK100MHZ(clk),.CPU_RESETN(resetn),.LED(led),.UART_RXD_OUT(tx));

  reg [7:0] rx;
  integer bitn, byten, fd;
  task get_byte;
    begin
      @(negedge tx);
      repeat(4) @(posedge clk);
      if(tx!==0) $fatal(1,"invalid UART start bit at byte %0d",byten);
      for(bitn=0;bitn<8;bitn=bitn+1) begin
        repeat(8) @(posedge clk);
        rx[bitn]=tx;
      end
      repeat(8) @(posedge clk);
      if(tx!==1) $fatal(1,"invalid UART stop bit at byte %0d",byten);
    end
  endtask

  initial begin
    fd=$fopen("uart_capture.bin","wb");
    if (!fd) $fatal(1,"cannot open uart_capture.bin");
    repeat(4) @(negedge clk);
    resetn=1;
    for(byten=0;byten<6+1280*6+5;byten=byten+1) begin
       get_byte();
       $fwrite(fd,"%c",rx);
    end
    $fclose(fd);
    if(led[2]!==1 || led[3]!==0) $fatal(1,"buffer not complete / error LED=%b",led);
    $display("FULL UART CAPTURE PASS: collected %0d UART bytes",6+1280*6+5);
    $finish;
  end

  initial begin
    #10000000;
    $fatal(1,"UART full-stream capture timeout");
  end
endmodule
