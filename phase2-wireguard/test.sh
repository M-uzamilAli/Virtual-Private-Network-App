#!/bin/bash
# Phase 2 checks. Run after phase2-wireguard/setup.sh as root.
check() {
  if ip netns exec "$1" ping -c 2 -W 1 "$2" > /dev/null 2>&1; then echo "PASS  $3"; else echo "FAIL  $3"; fi
}
echo "== Site-to-site (Demo 2) =="
check clientA 10.10.2.10 "Client A -> Client B through the tunnel"
check clientB 10.10.1.10 "Client B -> Client A through the tunnel"
echo "== Remote access (Demo 3) =="
check remote 10.10.1.10 "Remote (10.100.0.3) -> Client A"
check remote 10.10.2.10 "Remote (10.100.0.3) -> Client B"
echo "== Path: the main router is hidden inside the tunnel =="
ip netns exec clientA traceroute -n -q 1 10.10.2.10
echo "== Handshakes =="
ip netns exec routerA wg show wg0 | grep -E 'peer|endpoint|allowed|handshake|transfer'
