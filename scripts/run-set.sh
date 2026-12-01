#!/bin/bash
# All runs for one setup: 3 loss levels x 3 runs, plus the max packet test.
# Usage (as root):  bash scripts/run-set.sh <setup>      e.g. none, wireguard, openvpn-udp, openvpn-tcp
set -e
DIR="$(dirname "$0")"
for loss in 0 2 5; do
  for run in 1 2 3; do
    bash "$DIR/measure.sh" "$1" "$loss" "$run"
  done
done
bash "$DIR/maxpacket.sh" "$1"
