#!/bin/bash
# Phase 3: OpenVPN site-to-site Router A <-> Router B, for comparison with WireGuard.
# Usage (as root, after phase1-network/setup.sh):  sudo bash phase3-openvpn/setup.sh udp|tcp
# TLS with self-signed certificates checked by fingerprint (no CA needed), AES-256-GCM, userspace (no DCO).
set -e
PROTO=${1:-udp}
DIR=/tmp/ovpn
mkdir -p "$DIR"

pkill -f "openvpn --config $DIR" 2> /dev/null || true
sleep 0.5

echo "[1] certificates: one self-signed key + certificate per router"
for node in routerA routerB; do
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 30 \
    -subj "/CN=$node" -keyout "$DIR/$node.key" -out "$DIR/$node.crt" 2> /dev/null
done
FP_A=$(openssl x509 -in "$DIR/routerA.crt" -noout -fingerprint -sha256 | cut -d= -f2)
FP_B=$(openssl x509 -in "$DIR/routerB.crt" -noout -fingerprint -sha256 | cut -d= -f2)

if [ "$PROTO" = "tcp" ]; then P_A="tcp-server"; P_B="tcp-client"; else P_A="udp"; P_B="udp"; fi

echo "[2] configs: Router A waits, Router B connects to 10.0.0.1:1194 over $PROTO"
cat > "$DIR/routerA.conf" << EOF
dev tun0
proto $P_A
port 1194
local 10.0.0.1
tls-server
dh none
cert $DIR/routerA.crt
key $DIR/routerA.key
peer-fingerprint $FP_B
ifconfig 10.100.0.1 10.100.0.2
route 10.10.2.0 255.255.255.0
disable-dco
verb 1
EOF
cat > "$DIR/routerB.conf" << EOF
dev tun0
proto $P_B
remote 10.0.0.1 1194
tls-client
cert $DIR/routerB.crt
key $DIR/routerB.key
peer-fingerprint $FP_A
ifconfig 10.100.0.2 10.100.0.1
route 10.10.1.0 255.255.255.0
disable-dco
verb 1
EOF

echo "[3] start OpenVPN in both routers"
START=$(date +%s.%N)
ip netns exec routerA openvpn --config "$DIR/routerA.conf" --daemon --log "$DIR/routerA.log"
sleep 0.3
ip netns exec routerB openvpn --config "$DIR/routerB.conf" --daemon --log "$DIR/routerB.log"

echo "[4] wait for the tunnel"
for i in $(seq 1 100); do
  if ip netns exec clientA ping -c 1 -W 1 10.10.2.10 > /dev/null 2>&1 \
     && grep -q "Initialization Sequence Completed" "$DIR/routerB.log"; then
    END=$(date +%s.%N)
    echo "Tunnel up ($PROTO) after $(awk -v a="$START" -v b="$END" 'BEGIN { printf "%.2f", b - a }') s"
    exit 0
  fi
  sleep 0.1
done
echo "Tunnel did not come up; see $DIR/routerA.log and $DIR/routerB.log"
exit 1
