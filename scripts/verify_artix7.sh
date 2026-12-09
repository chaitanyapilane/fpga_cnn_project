#!/usr/bin/env bash
# Regression suite for original Artix-7 multi-network CNN accelerator.
# Run from anywhere: bash scripts/verify_artix7.sh
set -euo pipefail
cd "$(dirname "$0")/.."
command -v iverilog >/dev/null || { echo "Install Icarus Verilog: sudo apt install iverilog"; exit 2; }
command -v vvp >/dev/null || { echo "Icarus runtime (vvp) is missing"; exit 2; }

# Keep all generated simulation executables away from tracked source files.
OUT="${TMPDIR:-/tmp}/artix7-regression-$$"
mkdir -p "$OUT"
trap 'rm -rf "$OUT"' EXIT

sim() {
  local name="$1"; local top="$2"; shift 2
  echo "===== $name ====="
  iverilog -g2012 -Wall -s "$top" -o "$OUT/$name.vvp" "$@"
  vvp "$OUT/$name.vvp"
}

sim mac mac_tb rtl/pe_array/mac.v tb/mac_tb.v
sim tile tile_tb rtl/pe_array/tile.v tb/tile_tb.v
sim pe_array pe_array_tb rtl/pe_array/tile.v rtl/pe_array/pe_array.v tb/pe_array_tb.v
sim conv1 conv1_tb rtl/pe_array/tile.v tb/conv1_tb.v
sim long_beat multi_top_long_beat_tb rtl/pe_array/tile.v rtl/top/multi_top.v tb/multi_top_long_beat_tb.v
sim edf multi_top_tb rtl/pe_array/tile.v rtl/top/multi_top.v tb/multi_top_tb.v

# Check exact scheduler release cycles independently of CNN golden data.
for timing in "0 0" "0 1" "1 0" "3 7" "500 0"; do
  read -r release_a release_b <<< "$timing"
  iverilog -g2012 -Wall -s multi_top_release_tb \
    -Pmulti_top_release_tb.ARR_A="$release_a" \
    -Pmulti_top_release_tb.ARR_B="$release_b" \
    -o "$OUT/release.vvp" rtl/pe_array/tile.v \
    rtl/top/multi_top.v tb/multi_top_release_tb.v
  vvp "$OUT/release.vvp"
done

# Test registered arrival eligibility at zero, one and nonzero release times.
for timing in "0 1" "1 2" "3 7"; do
  read -r release_a release_b <<< "$timing"
  echo "===== EDF arrival boundary: A=$release_a B=$release_b ====="
  iverilog -g2012 -Wall -s multi_top_tb \
    -Pmulti_top_tb.ARR_A="$release_a" \
    -Pmulti_top_tb.ARR_B="$release_b" \
    -o "$OUT/edf_release.vvp" rtl/pe_array/tile.v \
    rtl/top/multi_top.v tb/multi_top_tb.v
  vvp "$OUT/edf_release.vvp"
done
echo "===== Static 2+2 (bit-exact; deadline misses allowed) ====="
iverilog -g2012 -Wall -s multi_top_tb -Pmulti_top_tb.SPLIT=2 -o "$OUT/static.vvp" rtl/pe_array/tile.v rtl/top/multi_top.v tb/multi_top_tb.v
vvp "$OUT/static.vvp"

sim behavioral_multi multi_tb rtl/pe_array/tile.v rtl/top/multi_ctrl.v tb/multi_tb.v
sim scheduler scheduler_tb rtl/scheduler/scheduler.v tb/scheduler_tb.v

# Check every exported layer against its corresponding integer golden vectors.
iverilog -g2012 -Wall -s layer_tb -o "$OUT/layer.vvp" rtl/pe_array/tile.v tb/layer_tb.v
for network in L S; do
  if [ "$network" = L ]; then cfg="tb/layers.cfg"; else cfg="tb/layers_smallcnn.cfg"; fi
  while read -r index outputs beats; do
    [ -n "$index" ] || continue
    echo "===== Layer ${network}${index}: ${outputs} outputs x ${beats} beats ====="
    vvp "$OUT/layer.vvp" "+NOUT=$outputs" "+BEATS=$beats" \
      "+FA=tb/${network}${index}_a.mem" "+FW=tb/${network}${index}_w.mem" \
      "+FE=tb/${network}${index}_exp.mem"
  done < "$cfg"
done

echo "PASS: all Artix-7 regression commands completed"
