#!/usr/bin/env python3
"""Verify every committed packed INT8 vector and INT32 golden output.

Pure Python: no torch, numpy, or network access. Exits nonzero on missing,
truncated, excess, or arithmetic-mismatched data. Run from any directory.
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
TB = ROOT / "tb"


def signed8(value: int) -> int:
    return value if value < 128 else value - 256


def read_hex(path: Path) -> list[int]:
    if not path.is_file():
        raise ValueError(f"Missing vector file: {path}")
    result = []
    with path.open(encoding="ascii") as src:
        for line_no, line in enumerate(src, 1):
            word = line.strip()
            if not word:
                continue
            try:
                result.append(int(word, 16))
            except ValueError as exc:
                raise ValueError(f"Non-hex data in {path}:{line_no}") from exc
    return result


def check(name: str, nout: int, beats: int) -> int:
    if nout <= 0 or beats <= 0:
        raise ValueError(f"Invalid dimensions for {name}: {nout} x {beats}")
    acts = read_hex(TB / f"{name}_a.mem")
    weights = read_hex(TB / f"{name}_w.mem")
    expected = read_hex(TB / f"{name}_exp.mem")
    if len(acts) != nout * beats or len(weights) != nout * beats:
        raise ValueError(
            f"{name}: expected {nout*beats} beats, got "
            f"{len(acts)} activations and {len(weights)} weights"
        )
    if len(expected) != nout:
        raise ValueError(f"{name}: expected {nout} results, got {len(expected)}")
    for i in range(nout):
        total = 0
        for beat in range(beats):
            word_a = acts[i * beats + beat]
            word_w = weights[i * beats + beat]
            if word_a >= 1 << 128 or word_w >= 1 << 128:
                raise ValueError(f"{name}: beat {i*beats+beat} exceeds 128 bits")
            for j in range(16):
                aa = signed8((word_a >> (8*j)) & 0xFF)
                ww = signed8((word_w >> (8*j)) & 0xFF)
                total += aa * ww
        if total & 0xFFFFFFFF != expected[i]:
            raise ValueError(
                f"{name} output {i}: calculated {total}, "
                f"reference {expected[i]} (unsigned32)"
            )
    print(f"PASS {name}: {nout} signed INT8 dot products ({beats} beats each)")
    return nout


def main() -> None:
    count = check("conv1", 3456, 2)
    for prefix, cfg in (("L", "layers.cfg"), ("S", "layers_smallcnn.cfg")):
        for line in (TB / cfg).read_text(encoding="ascii").splitlines():
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            layer, outputs, beats = (int(x) for x in line.split())
            count += check(f"{prefix}{layer}", outputs, beats)
    print(f"PASS: {count} total expected values verified, including conv1.")


if __name__ == "__main__":
    main()
