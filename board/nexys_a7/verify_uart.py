#!/usr/bin/env python3
"""Read the Nexys A7 UART output and independently check ALL CNN results.

Usage (Windows):
  py -3.12 -m pip install pyserial
  py -3.12 board/nexys_a7/verify_uart.py --list
  py -3.12 board/nexys_a7/verify_uart.py --port COM6

Open the USB-UART COM port, then press the Nexys CPU RESET pushbutton.
The FPGA transmits 'CNNA7\\n', 1280 * 6 binary bytes, 'END!\\n'.
"""
from __future__ import annotations

import argparse
import struct
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MAGIC = b"CNNA7\n"
FOOTER = b"END!\n"
PACKETS = 1280


def gold(path: Path, expected: int) -> list[int]:
    data = [int(s, 16) for s in path.read_text(encoding="ascii").split() if s.strip()]
    if len(data) != expected:
        raise ValueError(f"{path}: expected {expected}, got {len(data)}")
    return [v if v < 2**31 else v - 2**32 for v in data]


def receive(ser, deadline_seconds: float = 30.0):
    finish = time.monotonic() + deadline_seconds
    marker = bytearray()
    print("Serial port open. Press the FPGA CPU RESET button to start a fresh transfer.")
    while time.monotonic() < finish:
        b = ser.read(1)
        if not b:
            continue
        marker += b
        if marker.endswith(MAGIC):
            break
        if len(marker) > 256:
            del marker[:-len(MAGIC)]
    else:
        raise TimeoutError("No CNNA7 header: check board, bitstream, COM port, baud and reset")

    def read_exact(n: int) -> bytes:
        result = bytearray()
        while len(result) < n and time.monotonic() < finish:
            result.extend(ser.read(n - len(result)))
        if len(result) != n:
            raise TimeoutError(f"Incomplete UART packet stream: {len(result)}/{n} bytes")
        return bytes(result)

    payload = read_exact(PACKETS * 6)
    footer = read_exact(len(FOOTER))
    if footer != FOOTER:
        raise ValueError(f"Invalid UART trailer: {footer!r} (expected {FOOTER!r})")
    print(f"Received {PACKETS} CNN result records ({len(payload)} bytes)")
    return payload


def verify_payload(payload: bytes) -> tuple[int, int, int]:
    a = gold(ROOT / "tb/L1_exp.mem", 1024)
    b = gold(ROOT / "tb/S2_exp.mem", 256)
    expected = [a, b]
    seen = [set(), set()]
    errors = []
    if len(payload) != PACKETS * 6:
        raise ValueError(f"Unexpected payload length {len(payload)}")
    for i in range(PACKETS):
        tag, val = struct.unpack_from("<Hi", payload, i * 6)
        job = (tag >> 11) & 1
        idx = tag & 0x7FF
        if tag & 0xF000 or idx >= len(expected[job]):
            errors.append(f"record {i}: invalid tag=0x{tag:04x}")
            continue
        if idx in seen[job]:
            errors.append(f"record {i}: duplicate job={job} index={idx}")
        else:
            seen[job].add(idx)
        if val != expected[job][idx]:
            errors.append(f"record {i}: job={job} idx={idx}, FPGA={val} expected={expected[job][idx]}")
    if len(seen[0]) != 1024 or len(seen[1]) != 256:
        errors.append(f"incomplete: LeNet={len(seen[0])}/1024, SmallCNN={len(seen[1])}/256")
    for e in errors[:20]:
        print("ERROR:", e)
    if len(errors) > 20:
        print(f"... plus {len(errors) - 20} additional errors")
    print(f"LeNet L1: {len(seen[0])}/1024 unique outputs")
    print(f"SmallCNN S2: {len(seen[1])}/256 unique outputs")
    print(f"Errors: {len(errors)}")
    if errors:
        raise AssertionError("FPGA CNN result stream FAILS golden-vector verification")
    print("PASS: 1280/1280 real FPGA CNN outputs match the original signed INT32 golden vectors")
    return len(seen[0]), len(seen[1]), 0


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", help="COM port, e.g. COM6")
    parser.add_argument("--baud", type=int, default=115200)
    parser.add_argument("--list", action="store_true", help="List available serial ports")
    ns = parser.parse_args()
    try:
        import serial
        import serial.tools.list_ports
    except ImportError:
        sys.exit("Install pyserial with: py -3.12 -m pip install pyserial")
    if ns.list:
        for port in serial.tools.list_ports.comports():
            print(f"{port.device}: {port.description}")
        return
    if not ns.port:
        parser.error("select --port COMx, or pass --list")
    with serial.Serial(ns.port, ns.baud, timeout=0.25) as ser:
        ser.reset_input_buffer()
        verify_payload(receive(ser))


if __name__ == "__main__":
    main()
