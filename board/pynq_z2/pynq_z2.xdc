# PYNQ-Z2, XC7Z020-1CLG400C, 125-MHz external PL clock.
# Pins cross-checked with AMD/Xilinx PYNQ-Z2 educational constraints.
set_property -dict {PACKAGE_PIN H16 IOSTANDARD LVCMOS33} [get_ports clk125]
create_clock -name clk125 -period 8.000 -waveform {0 4.000} [get_ports clk125]

# BTN1, active high when pressed: synchronized in the top module.
set_property -dict {PACKAGE_PIN D20 IOSTANDARD LVCMOS33} [get_ports btn_reset]

# LD0 heartbeat, LD1 running, LD2 pass, LD3 fail.
set_property -dict {PACKAGE_PIN R14 IOSTANDARD LVCMOS33} [get_ports {led[0]}]
set_property -dict {PACKAGE_PIN P14 IOSTANDARD LVCMOS33} [get_ports {led[1]}]
set_property -dict {PACKAGE_PIN N16 IOSTANDARD LVCMOS33} [get_ports {led[2]}]
set_property -dict {PACKAGE_PIN M14 IOSTANDARD LVCMOS33} [get_ports {led[3]}]

# BTN1 is asynchronous; the 3-flop synchronizer registers carry ASYNC_REG.
set_false_path -from [get_ports btn_reset]
