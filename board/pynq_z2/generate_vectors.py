#!/usr/bin/env python3
"""Generate 8+8 deterministic layer-output demo vectors from repository test data."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "tb"
DEST = Path(__file__).resolve().parent / "data"
DEST.mkdir(exist_ok=True)
FILES = {
    "L1_a": 8 * 10,
    "L1_w": 8 * 10,
    "L1_exp": 8,
    "S2_a": 8 * 18,
    "S2_w": 8 * 18,
    "S2_exp": 8,
}

def int8(v):
    v &= 0xFF
    return v - 256 if v >= 128 else v

def dot(network, output_index, beats, a_data, w_data):
    total = 0
    for b in range(beats):
        addr = output_index * beats + b
        a, w = int(a_data[addr], 16), int(w_data[addr], 16)
        total += sum(
            int8(a >> (8 * i)) * int8(w >> (8 * i))
            for i in range(16)
        )
    return total & 0xFFFFFFFF

def main():
    data = {}
    for stem, count in FILES.items():
        src = SRC / (stem + ".mem")
        lines = [s.strip() for s in src.read_text().splitlines() if s.strip()]
        if len(lines) < count:
            raise ValueError(f"{src} has {len(lines)} lines; need {count}")
        data[stem] = lines[:count]

    for network, beats in (("L1", 10), ("S2", 18)):
        for i in range(8):
            actual = dot(network, i, beats,
                         data[network + "_a"], data[network + "_w"])
            expected = int(data[network + "_exp"][i], 16)
            if actual != expected:
                raise ValueError(f"{network} output {i}: {actual:x} != {expected:x}")

    for stem, lines in data.items():
        (DEST / (stem + "_demo.mem")).write_text("\n".join(lines) + "\n")
        print(f"{stem}: {len(lines)} words written")
    print("PASS: first 8 LeNet and 8 SmallCNN outputs match integer golden vectors.")

if __name__ == "__main__":
    main()
