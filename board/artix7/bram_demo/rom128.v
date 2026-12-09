// Clocked 128-bit constant ROM. One instance supplies one read port.
// Copies are intentional: the 4-tile accelerator can request 4 independent
// 128-bit words per cycle. Vivado's ROM_STYLE block attribute asks for BRAM.
module rom128 #(
  parameter DEPTH = 112,
  parameter INIT_FILE = "board/artix7/bram_demo/mem/acts128.mem"
)(
  input wire clk,
  input wire [6:0] address,
  output reg [127:0] data
);
  (* rom_style = "block" *) reg [127:0] contents [0:DEPTH-1];
  initial $readmemh(INIT_FILE, contents);
  always @(posedge clk)
    data <= contents[address];
endmodule
