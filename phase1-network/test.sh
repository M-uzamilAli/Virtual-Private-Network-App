#!/bin/bash
# Phase 1 checks: ping hop by hop, then end to end. Run after setup.sh as root.

check() {
  local room=$1 target=$2 label=$3
  if ip netns exec "$room" ping -c 2 -W 1 "$target" > /dev/null 2>&1; then
    echo "PASS  $label"
  else
    echo "FAIL  $label"
  fi
}

echo "== Hop by hop from Client A =="
check clientA 10.10.1.1  "Client A -> Router A      (10.10.1.1)"
check clientA 10.0.0.2   "Client A -> Main router   (10.0.0.2)"
check clientA 10.0.0.5   "Client A -> Router B      (10.0.0.5)"
check clientA 10.10.2.10 "Client A -> Client B      (10.10.2.10)"

echo "== Other paths =="
check clientB 10.10.1.10 "Client B -> Client A      (10.10.1.10)"
check remote  10.10.1.10 "Remote   -> Client A      (10.10.1.10)"
check remote  10.10.2.10 "Remote   -> Client B      (10.10.2.10)"

echo "== TTL proof (64 - 3 routers = 61) =="
ip netns exec clientA ping -c 1 10.10.2.10 | grep ttl

echo "== Path =="
if command -v traceroute > /dev/null; then
  ip netns exec clientA traceroute -n 10.10.2.10
else
  echo "traceroute not installed (sudo apt install traceroute)"
fi
