#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
command -v iverilog >/dev/null || { echo "Missing iverilog"; exit 2; }
command -v vvp >/dev/null || { echo "Missing vvp"; exit 2; }

python3 board/artix7/bram_demo/validate_demo_mem.py

tmp="${TMPDIR:-/tmp}/artix7-bram-demo-$$.vvp"
trap 'rm -f "$tmp"' EXIT
iverilog -g2012 -Wall -s tb_bram_demo -o "$tmp" \
  rtl/pe_array/tile.v rtl/top/multi_top.v \
  board/artix7/bram_demo/rom128.v \
  board/artix7/bram_demo/artix7_bram_demo_top.v \
  board/artix7/bram_demo/tb_bram_demo.v
vvp "$tmp"
