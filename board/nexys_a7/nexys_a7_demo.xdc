# Digilent Nexys A7-100T / Nexys 4 DDR, XC7A100T-CSG324-1
# Pins are taken from Digilent's official Nexys-A7-100T-Master.xdc:
# https://github.com/Digilent/digilent-xdc/blob/master/Nexys-A7-100T-Master.xdc
# This is NOT compatible with other Artix-7 board pinouts by default.
set_property -dict {PACKAGE_PIN E3 IOSTANDARD LVCMOS33} [get_ports CLK100MHZ]
create_clock -name sys_clk -period 10.000 -waveform {0.000 5.000} [get_ports CLK100MHZ]

# CPU_RESETN: active-low reset pushbutton.
set_property -dict {PACKAGE_PIN C12 IOSTANDARD LVCMOS33} [get_ports CPU_RESETN]

# LED0 heartbeat, LED1 UART active, LED2 1280 results captured,
# LED3 timeout/stream overflow.
set_property -dict {PACKAGE_PIN H17 IOSTANDARD LVCMOS33} [get_ports {LED[0]}]
set_property -dict {PACKAGE_PIN K15 IOSTANDARD LVCMOS33} [get_ports {LED[1]}]
set_property -dict {PACKAGE_PIN J13 IOSTANDARD LVCMOS33} [get_ports {LED[2]}]
set_property -dict {PACKAGE_PIN N14 IOSTANDARD LVCMOS33} [get_ports {LED[3]}]

# FPGA --> host USB-UART bridge (Digilent net name).
set_property -dict {PACKAGE_PIN D4 IOSTANDARD LVCMOS33} [get_ports UART_RXD_OUT]

# Nexys A7 configuration uses 3.3V Bank 0 (verify hardware revision).
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
