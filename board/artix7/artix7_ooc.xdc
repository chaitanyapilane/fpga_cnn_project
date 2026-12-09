# Target 100 MHz for the original Artix-7 accelerator's core clock.
# OOC module synthesis only: external memory and result ports are not physical I/O.
create_clock -name core_clk -period 10.000 [get_ports clk]
