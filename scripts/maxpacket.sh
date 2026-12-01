#!/bin/bash
# Largest ping that reaches Client B without being split (DF = don't fragment).
# Usage (as root):  bash scripts/maxpacket.sh <setup>
# Appends one row to results/maxpacket.csv
SETUP=$1
CSV="$(dirname "$0")/../results/maxpacket.csv"
[ -f "$CSV" ] || echo "setup,max_payload_b,max_ip_packet_b" > "$CSV"

low=0; high=1600
while [ $((high - low)) -gt 1 ]; do
  mid=$(((low + high) / 2))
  if ip netns exec clientA ping -M do -c 1 -W 1 -s "$mid" 10.10.2.10 > /dev/null 2>&1; then
    low=$mid
  else
    high=$mid
  fi
done

echo "$SETUP,$low,$((low + 28))" | tee -a "$CSV"
