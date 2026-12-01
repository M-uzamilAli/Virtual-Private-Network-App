#!/bin/bash
# Phase 2: WireGuard on top of the Phase 1 network.
#   Site-to-site: Router A (10.100.0.1) <-> Router B (10.100.0.2), carries 10.10.1.0/24 <-> 10.10.2.0/24
#   Remote access: Remote client (10.100.0.3) -> Router A, reaches both offices
# Run as root after phase1-network/setup.sh:  sudo bash phase2-wireguard/setup.sh
set -e
KEYS=/tmp/wg-keys
mkdir -p "$KEYS"

echo "[1] keys: one private/public key pair per tunnel end"
for node in routerA routerB remote; do
  wg genkey | tee "$KEYS/$node.key" | wg pubkey > "$KEYS/$node.pub"
done
PUB_A=$(cat "$KEYS/routerA.pub"); PUB_B=$(cat "$KEYS/routerB.pub"); PUB_R=$(cat "$KEYS/remote.pub")

echo "[2] tunnel cards: wg0 in Router A, Router B and the remote client"
for node in routerA routerB remote; do
  ip -n "$node" link del wg0 2> /dev/null || true
  ip -n "$node" link add wg0 type wireguard
done
ip -n routerA addr add 10.100.0.1/24 dev wg0
ip -n routerB addr add 10.100.0.2/24 dev wg0
ip -n remote  addr add 10.100.0.3/24 dev wg0

echo "[3] peers: who is at the other end, where to reach them, what lives behind them"
ip netns exec routerA wg set wg0 private-key "$KEYS/routerA.key" listen-port 51820 \
  peer "$PUB_B" endpoint 10.0.0.5:51820 allowed-ips 10.100.0.2/32,10.10.2.0/24 \
  peer "$PUB_R" allowed-ips 10.100.0.3/32
ip netns exec routerB wg set wg0 private-key "$KEYS/routerB.key" listen-port 51820 \
  peer "$PUB_A" endpoint 10.0.0.1:51820 allowed-ips 10.100.0.1/32,10.100.0.3/32,10.10.1.0/24
ip netns exec remote  wg set wg0 private-key "$KEYS/remote.key" \
  peer "$PUB_A" endpoint 10.0.0.1:51820 allowed-ips 10.100.0.0/24,10.10.1.0/24,10.10.2.0/24 \
  persistent-keepalive 25

echo "[4] switch on"
for node in routerA routerB remote; do
  ip -n "$node" link set wg0 up
done

echo "[5] routes: send the other office's traffic into the tunnel"
ip -n routerA route add 10.10.2.0/24 dev wg0
ip -n routerB route add 10.10.1.0/24 dev wg0
ip -n remote  route add 10.10.1.0/24 dev wg0
ip -n remote  route add 10.10.2.0/24 dev wg0

echo "[6] setup time: from now until the first ping crosses the tunnel (includes the WireGuard handshake)"
START=$(date +%s.%N)
until ip netns exec clientA ping -c 1 -W 1 10.10.2.10 > /dev/null 2>&1; do sleep 0.01; done
END=$(date +%s.%N)
echo "Tunnel up after $(awk -v a="$START" -v b="$END" 'BEGIN { printf "%.3f", b - a }') s"
echo "Done. Tunnel MTU: $(ip -n routerA -o link show wg0 | grep -oE 'mtu [0-9]+')"
