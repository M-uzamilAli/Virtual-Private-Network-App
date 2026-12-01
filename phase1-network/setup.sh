#!/bin/bash
# Phase 1: base network. 6 namespaces (rooms), 5 veth cables, routing. No VPN.
# Run as root:  sudo bash phase1-network/setup.sh
set -e

ROOMS="clientA routerA main routerB clientB remote"

echo "[0] cleanup: delete old rooms (their cables go with them)"
for room in $ROOMS; do
  ip netns del "$room" 2>/dev/null || true
done

echo "[1] rooms: create 6 namespaces"
for room in $ROOMS; do
  ip netns add "$room"
done

echo "[2] cables: create 5 veth pairs (name = this room - other room)"
ip link add cA-rA    type veth peer name rA-cA      # Client A  <-> Router A
ip link add rA-main  type veth peer name main-rA    # Router A  <-> Main router
ip link add rB-main  type veth peer name main-rB    # Router B  <-> Main router
ip link add cB-rB    type veth peer name rB-cB      # Client B  <-> Router B
ip link add rem-main type veth peer name main-rem   # Remote    <-> Main router

echo "[3] plug in: move each cable end into its room"
ip link set cA-rA    netns clientA
ip link set rA-cA    netns routerA
ip link set rA-main  netns routerA
ip link set main-rA  netns main
ip link set main-rB  netns main
ip link set main-rem netns main
ip link set rB-main  netns routerB
ip link set rB-cB    netns routerB
ip link set cB-rB    netns clientB
ip link set rem-main netns remote

echo "[4] addresses"
ip -n clientA addr add 10.10.1.10/24 dev cA-rA      # Office A LAN 10.10.1.0/24
ip -n routerA addr add 10.10.1.1/24  dev rA-cA
ip -n routerA addr add 10.0.0.1/30   dev rA-main    # Link A 10.0.0.0/30
ip -n main    addr add 10.0.0.2/30   dev main-rA
ip -n routerB addr add 10.0.0.5/30   dev rB-main    # Link B 10.0.0.4/30
ip -n main    addr add 10.0.0.6/30   dev main-rB
ip -n remote  addr add 10.0.0.9/30   dev rem-main   # Remote link 10.0.0.8/30
ip -n main    addr add 10.0.0.10/30  dev main-rem
ip -n routerB addr add 10.10.2.1/24  dev rB-cB      # Office B LAN 10.10.2.0/24
ip -n clientB addr add 10.10.2.10/24 dev cB-rB

echo "[5] switch on: every card plus each room's loopback"
for room in $ROOMS; do
  ip -n "$room" link set lo up
done
ip -n clientA link set cA-rA    up
ip -n routerA link set rA-cA    up
ip -n routerA link set rA-main  up
ip -n main    link set main-rA  up
ip -n main    link set main-rB  up
ip -n main    link set main-rem up
ip -n routerB link set rB-main  up
ip -n routerB link set rB-cB    up
ip -n clientB link set cB-rB    up
ip -n remote  link set rem-main up

echo "[5b] offloading off: send real 1500 B packets, not 64 KB bundles"
for pair in "clientA cA-rA" "routerA rA-cA" "routerA rA-main" "main main-rA" "main main-rB" \
            "main main-rem" "routerB rB-main" "routerB rB-cB" "clientB cB-rB" "remote rem-main"; do
  set -- $pair
  ip netns exec "$1" ethtool -K "$2" tso off gso off gro off > /dev/null
done

echo "[6] routes"
ip -n clientA route add default via 10.10.1.1       # anything else -> Router A
ip -n routerA route add default via 10.0.0.2        # anything else -> Main router
ip -n routerB route add default via 10.0.0.6        # anything else -> Main router
ip -n clientB route add default via 10.10.2.1       # anything else -> Router B
ip -n remote  route add default via 10.0.0.10       # anything else -> Main router
ip -n main    route add 10.10.1.0/24 via 10.0.0.1   # office A is behind Router A (baseline only)
ip -n main    route add 10.10.2.0/24 via 10.0.0.5   # office B is behind Router B (baseline only)

echo "[7] forwarding: turn the three routers into routers"
for room in routerA main routerB; do
  ip netns exec "$room" sysctl -q -w net.ipv4.ip_forward=1
done

echo "Done. Rooms:"
ip netns list
