#!/bin/bash
case "$2" in
  commit)   P="p01 p02" ;;
  reveal)   P="p03 p04 p05" ;;
  complain) P="p06 p07 p08" ;;
  resolve)  P="p09 p10" ;;
  end)      P="p11 p12 p13" ;;
  invariants)  P="i1 i2 i3 i4" ;;
  *) echo "usage: bash phase.sh reports/fixed.txt commit|reveal|complain|resolve|end|invariants"; exit 1 ;;
esac
clear
echo "=== $1 - phase: $2 ==="
echo
for p in $P; do
  awk -v P="$p" '/^[A-Za-z0-9_]+\(.*\): /{show = index($0, P"_") == 1} show' "$1"
done
