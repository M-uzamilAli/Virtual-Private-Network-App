#!/bin/bash
# Live demo, one step at a time. Press Enter to go to the next step.
# Run as root from the repo folder:  sudo bash demo.sh
cd "$(dirname "$0")"
step() { echo; echo "================ $1 ================"; }
next() { echo; read -r -p ">> Press Enter for the next step " _; }

step "1. Build the network: 6 namespaces, 5 virtual cables, no VPN"
bash phase1-network/setup.sh > /dev/null
ip netns list
next

step "2. Baseline: every hop answers, TTL 61 = 3 routers, traceroute = 4 hops"
bash phase1-network/test.sh
next

step "3. Without VPN the main router (the internet) reads the real addresses"
ip netns exec main timeout 4 tcpdump -n -c 2 -i main-rA icmp 2> /dev/null &
sleep 1; ip netns exec clientA ping -c 2 -q 10.10.2.10 > /dev/null; wait
next

step "4. WireGuard on: site-to-site + remote access, main router hidden (3 hops)"
bash phase2-wireguard/setup.sh > /dev/null
bash phase2-wireguard/test.sh
next

step "5. With WireGuard the main router only sees Router A -> Router B, UDP 51820"
ip netns exec main timeout 4 tcpdump -n -c 2 -i main-rA udp port 51820 2> /dev/null &
sleep 1; ip netns exec clientA ping -c 2 -q 10.10.2.10 > /dev/null; wait
echo "(84 B ping becomes 156 B on the wire: +72 B WireGuard overhead)"
next

step "6. MTU: the tunnel MTU is 1420, so the largest ping is 1392 B, not 1472 B"
echo "-- 1392 B with DF (fits):"
ip netns exec clientA ping -M do -c 1 -s 1392 10.10.2.10 | grep -E 'bytes from|Frag'
echo "-- 1472 B with DF (too big, Router A answers 'fragmentation needed'):"
ip netns exec clientA ping -M do -c 1 -s 1472 10.10.2.10 | grep -E 'bytes from|Frag'
next

step "7. OpenVPN over UDP: TLS handshake, then the same ping through tun0"
bash phase1-network/setup.sh > /dev/null
bash phase3-openvpn/setup.sh udp | grep -E 'Tunnel'
ip netns exec clientA ping -c 2 10.10.2.10 | grep -E 'bytes from'
echo "-- what the internet sees (UDP 1194, 84 B ping becomes 140 B: +56 B):"
ip netns exec main timeout 4 tcpdump -n -v -c 1 -i main-rA 'udp port 1194 and ip[2:2] == 140' 2> /dev/null &
sleep 1; ip netns exec clientA ping -c 1 -q 10.10.2.10 > /dev/null; wait
next

step "8. OpenVPN over TCP: same tunnel carried inside a TCP connection (TCP inside TCP)"
bash phase1-network/setup.sh > /dev/null
bash phase3-openvpn/setup.sh tcp | grep -E 'Tunnel'
ip netns exec clientA ping -c 2 10.10.2.10 | grep -E 'bytes from'
echo "-- what the internet sees (TCP 1194):"
ip netns exec main timeout 4 tcpdump -n -c 2 -i main-rA tcp port 1194 2> /dev/null &
sleep 1; ip netns exec clientA ping -c 1 -q 10.10.2.10 > /dev/null; wait
pkill -f "openvpn --config /tmp/ovpn" 2> /dev/null
next

step "9. Results: 4 setups x 3 loss levels x 3 runs (results/summary.md)"
cat results/summary.md
echo; echo "Graphs: results/throughput.png, results/rtt.png, results/cpu.png"
