# Clock-only constraint for board-neutral 100 MHz OOC implementation.
# No PACKAGE_PIN/IOSTANDARD are specified: this is NOT bitstream-ready.
create_clock -name core_clk -period 10.000 -waveform {0 5} [get_ports clk]
