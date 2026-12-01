#!/bin/bash
# One measurement run, Client A -> Client B, with packet loss set on the main router.
# Usage (as root):  bash scripts/measure.sh <setup> <loss%> <run>
# Example:          bash scripts/measure.sh none 2 1
# Appends one row to results/results.csv
set -e

SETUP=$1
LOSS=$2
RUN=$3
DURATION=10
CSV="$(dirname "$0")/../results/results.csv"

mkdir -p "$(dirname "$CSV")"
if [ ! -f "$CSV" ]; then
  echo "setup,loss_pct,run,throughput_mbps,retransmits,rtt_avg_ms,rtt_mdev_ms,ping_loss_pct,cpu_pct" > "$CSV"
fi

# 1. packet loss on both main router links (data goes out main-rB, ACKs go out main-rA)
for dev in main-rA main-rB; do
  ip netns exec main tc qdisc replace dev "$dev" root netem loss "${LOSS}%"
done

# 2. delay: 20 pings
PING=$(ip netns exec clientA ping -c 20 -i 0.2 -q 10.10.2.10 || true)
PING_LOSS=$(echo "$PING" | grep -oE '[0-9.]+% packet loss' | grep -oE '^[0-9.]+')
RTT=$(echo "$PING" | grep -oE '= [0-9.]+/[0-9.]+/[0-9.]+/[0-9.]+' | tr -d '= ')
RTT_AVG=$(echo "$RTT" | cut -d/ -f2)
RTT_MDEV=$(echo "$RTT" | cut -d/ -f4)

# 3. speed: iperf3 TCP for $DURATION seconds, with whole-machine CPU measured around it
ip netns exec clientB iperf3 -s -1 -D
sleep 0.5
read -r _ u n s idle io irq sirq _ < /proc/stat
BUSY1=$((u + n + s + irq + sirq)); TOTAL1=$((BUSY1 + idle + io))
JSON=$(ip netns exec clientA iperf3 -c 10.10.2.10 -t "$DURATION" -J)
read -r _ u n s idle io irq sirq _ < /proc/stat
BUSY2=$((u + n + s + irq + sirq)); TOTAL2=$((BUSY2 + idle + io))
CPU=$(awk -v b=$((BUSY2 - BUSY1)) -v t=$((TOTAL2 - TOTAL1)) 'BEGIN { printf "%.1f", 100 * b / t }')

read -r MBPS RETR < <(echo "$JSON" | python3 -c '
import json, sys
d = json.load(sys.stdin)["end"]
print(round(d["sum_received"]["bits_per_second"] / 1e6, 1), d["sum_sent"].get("retransmits", 0))')

# 4. remove the loss again
for dev in main-rA main-rB; do
  ip netns exec main tc qdisc del dev "$dev" root 2>/dev/null || true
done

echo "$SETUP,$LOSS,$RUN,$MBPS,$RETR,$RTT_AVG,$RTT_MDEV,$PING_LOSS,$CPU" | tee -a "$CSV"
