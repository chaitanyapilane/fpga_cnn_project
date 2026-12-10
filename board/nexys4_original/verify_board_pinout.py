#!/usr/bin/env python3
"""Guard against accidentally building the original Nexys4 with DDR/A7 pins.

Pin values originate from Digilent Nexys-4-Master.xdc (original Rev B).
The actual bitstream still requires a real Vivado build and board test.
"""
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent
XDC = HERE / "nexys4_original_cnn_demo.xdc"
BUILD = HERE / "build_bitstream.tcl"

EXPECTED = {
    "CLK100MHZ": "E3",
    "CPU_RESETN": "C12",
    "LED[0]": "T8",
    "LED[1]": "V9",
    "LED[2]": "R8",
    "LED[3]": "T6",
    "UART_RXD_OUT": "D4",
}

def verify():
    xdc = XDC.read_text(encoding="utf-8")
    pins = {}
    for line in xdc.splitlines():
        if line.lstrip().startswith("#"):
            continue
        m = re.search(r"PACKAGE_PIN\s+(\w+).*?\[get_ports\s+(?:\{([^}]+)\}|([A-Za-z0-9_]+))\]", line)
        if m:
            pin, net = m.group(1), (m.group(2) or m.group(3)).strip()
            if net in pins:
                raise AssertionError(f"Repeated XDC assignment to {net}")
            pins[net] = pin

    assert pins == EXPECTED, f"Original Nexys4 pin mapping mismatch: {pins} != {EXPECTED}"
    assert len(set(pins.values())) == len(pins), f"Multiple nets mapped to same FPGA pin: {pins}"
    assert {pins["LED[0]"], pins["LED[1]"], pins["LED[2]"], pins["LED[3]"]}.isdisjoint(
        {"H17", "K15", "J13", "N14"}
    ), "Oops: mixed in Nexys4 DDR / Nexys A7 LED mapping"

    builder = BUILD.read_text(encoding="utf-8")
    assert "set xdc [file join $repo board nexys4_original nexys4_original_cnn_demo.xdc]" in builder
    assert "synth_design -top nexys_a7_cnn_demo -part $part" in builder
    assert "write_bitstream -force [file join $out nexys4_original_cnn_demo.bit]" in builder
    assert "get_timing_paths" in builder

    print("PASS: original Nexys4 clock/reset/UART/LED pin mapping matches Digilent Rev B")
    print("PASS: full-chip board builder loads dedicated original Nexys4 XDC")
    print("PASS: no newer Nexys A7/DDR LED pins used")

if __name__ == "__main__":
    verify()
