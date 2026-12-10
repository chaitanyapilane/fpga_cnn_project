# Digilent NEXYS 4 ORIGINAL, REV B (2013), XC7A100T-CSG324-1.
# NOT Nexys 4 DDR, NOT Nexys A7. Different LED pin mapping.
#
# Original-board official Digilent master constraints:
# https://github.com/Digilent/digilent-xdc/blob/master/Nexys-4-Master.xdc
# Compare closely to PCB silkscreen ("NEXYS4", not "NEXYS4 DDR").
#
# 100 MHz oscillator
set_property -dict {PACKAGE_PIN E3 IOSTANDARD LVCMOS33} [get_ports CLK100MHZ]
create_clock -name sys_clk -period 10.000 -waveform {0 5} [get_ports CLK100MHZ]

# CPU RESET pushbutton, active low (pin matches newer Nexys models).
set_property -dict {PACKAGE_PIN C12 IOSTANDARD LVCMOS33} [get_ports CPU_RESETN]

# Original Nexys 4 indicator LEDs LD0, LD1, LD2, LD3.
# Note: newer Nexys A7 uses H17/K15/J13/N14 instead -- DO NOT REUSE!
set_property -dict {PACKAGE_PIN T8 IOSTANDARD LVCMOS33} [get_ports {LED[0]}]
set_property -dict {PACKAGE_PIN V9 IOSTANDARD LVCMOS33} [get_ports {LED[1]}]
set_property -dict {PACKAGE_PIN R8 IOSTANDARD LVCMOS33} [get_ports {LED[2]}]
set_property -dict {PACKAGE_PIN T6 IOSTANDARD LVCMOS33} [get_ports {LED[3]}]

# FPGA transmit --> FTDI USB/UART bridge, original Nexys 4 "UART_RXD_OUT".
set_property -dict {PACKAGE_PIN D4 IOSTANDARD LVCMOS33} [get_ports UART_RXD_OUT]

set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.GENERAL.COMPRESS TRUE [current_design]
