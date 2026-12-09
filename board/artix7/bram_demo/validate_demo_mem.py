#!/usr/bin/env python3
"""Independently check the compact BRAM demo ROM images against INT8 math."""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
DEMO = ROOT / "board/artix7/bram_demo/mem"


def mem(name, digits):
    items = (DEMO / name).read_text(encoding="ascii").splitlines()
    for x in items:
        if len(x) != digits or any(c not in "0123456789abcdefABCDEF" for c in x):
            raise ValueError(f"{name}: expected {digits}-digit hex words")
    return [int(x, 16) for x in items]


def signed8(x):
    return x - 256 if x >= 128 else x


def dot(arr_a, arr_w):
    total = 0
    for a, w in zip(arr_a, arr_w):
        for j in range(16):
            total += signed8((a >> (j*8)) & 255) * signed8((w >> (j*8)) & 255)
    return total & 0xffffffff


def main():
    act = mem("acts128.mem", 32)
    wt = mem("weights128.mem", 32)
    gold_l = mem("golden_lenet.mem", 8)
    gold_s = mem("golden_smallcnn.mem", 8)
    assert len(act) == len(wt) == 112, "Expected 40+72 beats"
    assert len(gold_l) == len(gold_s) == 4, "Expected 4 outputs each"
    for name, offset, beats, expected in (
        ("LeNet L1", 0, 10, gold_l),
        ("SmallCNN S2", 40, 18, gold_s),
    ):
        for i in range(4):
            start = offset+i*beats
            actual = dot(act[start:start+beats], wt[start:start+beats])
            if actual != expected[i]:
                raise ValueError(f"{name}[{i}]: actual {actual:#x}, reference {expected[i]:#x}")
        print(f"PASS: BRAM images for {name}: 4 outputs x {beats} beats")
    print("PASS: all 8 demo golden outputs mathematically verified")


if __name__ == "__main__":
    main()
