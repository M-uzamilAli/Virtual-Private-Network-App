#!/bin/bash
# Live demo, one step at a time, in plain words. Press Enter to go to the next step.
# Run as root from the repo folder:  sudo bash demo.sh
cd "$(dirname "$0")"

step() { echo; echo "================ $1 ================"; }
next() { echo; read -r -p ">> Press Enter for the next step " _; }

# "OK / FAIL" check: can <room> reach <address>?
reach() {
  if ip netns exec "$1" ping -c 2 -W 1 "$2" > /dev/null 2>&1; then echo "  OK    $3"; else echo "  FAIL  $3"; fi
}

# Friendly name for each address on the path
name() {
  case "$1" in
    10.10.1.1) echo "Router A" ;; 10.0.0.2) echo "Main router" ;; 10.0.0.5) echo "Router B" ;;
    10.100.0.2) echo "Router B (through the tunnel)" ;; 10.10.2.10) echo "Client B" ;; *) echo "$1" ;;
  esac
}

# The route from Client A to Client B, as names
route() {
  local path="Client A" hops=0
  for ip in $(ip netns exec clientA traceroute -n -q 1 10.10.2.10 2> /dev/null | awk 'NR > 1 {print $2}'); do
    path="$path -> $(name "$ip")"; hops=$((hops + 1))
  done
  echo "  Route: $path   ($hops hops)"
}

# What the main router sees for one ping from Client A: sender -> receiver, protocol, size
seen() {
  ip netns exec main tshark -i main-rA -c 1 -a duration:6 -f "$1" -T fields \
    -e ip.src -e ip.dst -e _ws.col.Protocol -e ip.len 2> /dev/null > /tmp/demo_seen &
  sleep 2; ip netns exec clientA ping -c 1 -q 10.10.2.10 > /dev/null; wait
  read -r src dst proto len < /tmp/demo_seen
  echo "  The main router (the internet) sees: $src -> $dst, $proto, $len bytes"
}

step "1. Build the network (no VPN)"
bash phase1-network/setup.sh > /dev/null
echo "  6 devices created: Client A, Router A, Main router (the internet), Router B, Client B, Remote laptop"
echo "  5 virtual cables connect them"
next

step "2. Baseline: does every device reach the next one?"
reach clientA 10.10.1.1  "Client A -> Router A"
reach clientA 10.0.0.2   "Client A -> Main router"
reach clientA 10.0.0.5   "Client A -> Router B"
reach clientA 10.10.2.10 "Client A -> Client B"
reach remote  10.10.1.10 "Remote laptop -> Client A"
route
TTL=$(ip netns exec clientA ping -c 1 10.10.2.10 | grep -oE 'ttl=[0-9]+' | cut -d= -f2)
echo "  Reply arrived with TTL $TTL: started at 64, so it passed $((64 - TTL)) routers"
next

step "3. Without a VPN, the internet can read everything"
seen "icmp and icmp[0] == 8"
echo "  -> real office addresses and the ping itself are visible (84 bytes, the normal size)"
next

step "4. WireGuard on: offices and remote laptop through the tunnel"
bash phase2-wireguard/setup.sh > /dev/null
reach clientA 10.10.2.10 "Office A -> Office B through the tunnel"
reach clientB 10.10.1.10 "Office B -> Office A through the tunnel"
reach remote  10.10.1.10 "Remote laptop -> Office A (remote access)"
reach remote  10.10.2.10 "Remote laptop -> Office B (remote access)"
route
echo "  -> the main router is no longer on the route: it is hidden inside the tunnel"
HS=$(ip netns exec routerA wg show wg0 latest-handshakes | awk '$2 > 0' | wc -l)
echo "  Tunnel status: Router A has a live connection with $HS partners (Router B and the remote laptop)"
next

step "5. With WireGuard, the internet only sees the two routers"
seen "udp port 51820 and src host 10.0.0.1"
echo "  -> 10.0.0.1 is Router A, 10.0.0.5 is Router B; the real addresses and the ping are locked inside"
echo "  -> the same 84-byte ping is now 156 bytes: +72 bytes of wrapper"
next

step "6. Biggest packet through the tunnel"
if ip netns exec clientA ping -M do -c 1 -W 1 -s 1392 10.10.2.10 > /dev/null 2>&1; then
  echo "  1420-byte packet: passes"
else
  echo "  1420-byte packet: blocked"
fi
LIMIT=$(ip netns exec clientA ping -M do -c 1 -W 1 -s 1472 10.10.2.10 2>&1 | grep -oE 'mtu = [0-9]+' | grep -oE '[0-9]+')
echo "  1500-byte packet: too big; Router A tells Client A the limit is ${LIMIT:-1420} bytes"
echo "  -> the cable still carries 1500 bytes, so the tunnel keeps 80 bytes free for its wrapper"
next

step "7. OpenVPN over UDP (for comparison)"
bash phase1-network/setup.sh > /dev/null
UP=$(bash phase3-openvpn/setup.sh udp | grep -oE '[0-9.]+ s$')
echo "  Tunnel ready after $UP   (WireGuard: a few milliseconds)"
reach clientA 10.10.2.10 "Office A -> Office B through OpenVPN"
seen "udp port 1194 and src host 10.0.0.1 and greater 130"
echo "  -> the same 84-byte ping is now 140 bytes: +56 bytes of wrapper"
next

step "8. OpenVPN over TCP (tunnel inside a TCP connection)"
bash phase1-network/setup.sh > /dev/null
UP=$(bash phase3-openvpn/setup.sh tcp | grep -oE '[0-9.]+ s$')
echo "  Tunnel ready after $UP"
reach clientA 10.10.2.10 "Office A -> Office B through OpenVPN over TCP"
seen "tcp port 1194 and src host 10.0.0.1 and greater 170"
echo "  -> the same 84-byte ping is now 166 bytes: +82 bytes, the heaviest wrapper"
echo "  -> every packet must also be acknowledged, and one lost packet holds up everything behind it"
pkill -x openvpn 2> /dev/null
next

step "9. Results: 4 setups x 3 loss levels x 3 runs = 36 runs (averages)"
python3 - << 'EOF'
import csv, statistics
rows = list(csv.DictReader(open("results/results.csv")))
def avg(setup, loss, col):
    v = [float(r[col]) for r in rows if r["setup"] == setup and r["loss_pct"] == loss]
    return statistics.mean(v)
names = [("none", "No VPN"), ("wireguard", "WireGuard"), ("openvpn-udp", "OpenVPN-UDP"), ("openvpn-tcp", "OpenVPN-TCP")]
size = {"none": "84 B", "wireguard": "156 B", "openvpn-udp": "140 B", "openvpn-tcp": "166 B"}
print(f"  {'':13}{'Speed':>12}{'Delay':>10}{'CPU':>8}{'Ping size':>11}{'Speed':>10}{'Delay':>10}")
print(f"  {'':13}{'0% loss':>12}{'0% loss':>10}{'':>8}{'':>11}{'5% loss':>10}{'5% loss':>10}")
for key, label in names:
    print(f"  {label:13}{avg(key,'0','throughput_mbps'):>7,.0f} Mb/s{avg(key,'0','rtt_avg_ms'):>7.2f} ms"
          f"{avg(key,'0','cpu_pct'):>7.0f}%{size[key]:>11}{avg(key,'5','throughput_mbps'):>5,.0f} Mb/s"
          f"{avg(key,'5','rtt_avg_ms'):>7.2f} ms")
EOF
echo
echo "  -> every VPN makes packets bigger and slower; OpenVPN over TCP gets big delays when packets are lost"
echo "  Full numbers: results/summary.md and REPORT.pdf"
