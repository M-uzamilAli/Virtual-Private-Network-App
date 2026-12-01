#!/bin/bash
# Packet capture evidence: ping Client A -> Client B with a small (84 B) and a large (1400 B) IP packet,
# captured on the main router's link to Router A (what "the internet" sees).
# If a wg0 tunnel exists, the same pings are also captured inside the tunnel on Router A.
# Usage (as root):  bash scripts/capture.sh <setup>      -> captures/<setup>-*.pcapng
SETUP=$1
OUT="$(cd "$(dirname "$0")/.." && pwd)/captures"
mkdir -p "$OUT"

start() { ip netns exec "$1" tshark -q -i "$2" -a duration:6 -w "$3" > /dev/null 2>&1 & }

start main main-rA "$OUT/$SETUP-main-link.pcapng"
for tun in wg0 tun0; do
  if ip -n routerA link show "$tun" > /dev/null 2>&1; then
    start routerA "$tun" "$OUT/$SETUP-inside-tunnel.pcapng"
  fi
done
sleep 2
ip netns exec clientA ping -c 2 -q 10.10.2.10 > /dev/null
ip netns exec clientA ping -c 2 -q -s 1372 10.10.2.10 > /dev/null
wait

echo "== $SETUP: packets seen on the main router link (IP length, more-fragments flag, fragment offset) =="
tshark -r "$OUT/$SETUP-main-link.pcapng" -T fields -e ip.src -e ip.dst -e _ws.col.Protocol -e ip.len \
  -e ip.flags.mf -e ip.frag_offset 2> /dev/null | awk '$1 == "10.10.1.10" || $1 == "10.0.0.1"' | head -8
if [ -f "$OUT/$SETUP-inside-tunnel.pcapng" ]; then
  echo "== $SETUP: same packets inside the tunnel (IP length) =="
  tshark -r "$OUT/$SETUP-inside-tunnel.pcapng" -T fields -e ip.src -e ip.dst -e _ws.col.Protocol -e ip.len 2> /dev/null \
    | awk '$1 == "10.10.1.10"' | head -4
fi
chmod a+r "$OUT"/*.pcapng
