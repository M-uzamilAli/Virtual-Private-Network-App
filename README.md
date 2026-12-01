# Virtual Private Network App

**Remote-Access and Site-to-Site VPN with WireGuard: Tunneling, Overhead and MTU**

FAST-NUCES · Computer Networks · Dr. Ghufran Ahmed
Muzammil Ali (24K-1023) · Syed Muhammad Muzammil (24K-0887) · Abdul Rafay (24K-0800)

## Overview

A study of how VPN tunneling affects packet size, effective MTU, latency, throughput and loss. We build
site-to-site and remote-access VPNs with **WireGuard**, plus **OpenVPN** (UDP and TCP) for comparison, inside one
Linux machine using network namespaces, then measure and compare them under 0%, 2% and 5% packet loss.

## Deliverables in this repository

| Deliverable | Where |
|---|---|
| Project proposal (PDF) | [`CN_PROPOSAL_Project.pdf`](CN_PROPOSAL_Project.pdf) |
| Architecture diagram + addressing plan | [`ARCHITECTURE.md`](ARCHITECTURE.md) |
| Packet capture evidence (.pcapng + annotated screenshots) | [`captures/`](captures/) |
| Experimental evaluation (raw CSV, summary, graphs) | [`results/`](results/) |
| Technical report | [`REPORT.pdf`](REPORT.pdf) |
| AI-use disclosure | [`AI-USE.md`](AI-USE.md) |
| Working POC (scripts) + live demo script | `phase1-network/`, `phase2-wireguard/`, `phase3-openvpn/`, [`demo.sh`](demo.sh) |

## Topology (details in [ARCHITECTURE.md](ARCHITECTURE.md))

```mermaid
flowchart LR
  CA["Client A<br/>10.10.1.10"] --- RA["Router A<br/>10.10.1.1 / 10.0.0.1"]
  RA ---|10.0.0.0/30| M["Main router<br/>the internet, netem loss"]
  M ---|10.0.0.4/30| RB["Router B<br/>10.0.0.5 / 10.10.2.1"]
  RB --- CB["Client B<br/>10.10.2.10"]
  RC["Remote client<br/>10.0.0.9"] ---|10.0.0.8/30| M
  RA <-.->|"VPN tunnel 10.100.0.0/24"| RB
  RC -.->|"remote access 10.100.0.3"| RA
```

## Requirements

Linux (tested on WSL2 Ubuntu 26.04, kernel 6.18) with root access and:

```bash
sudo apt install iproute2 iputils-ping traceroute ethtool iperf3 tcpdump tshark wireguard-tools openvpn openssl python3-matplotlib
```

## How to reproduce

Run everything as root from the repository folder.

```bash
# 1. Base network (6 namespaces, 5 veth cables, routing, offloading off) and its checks
sudo bash phase1-network/setup.sh
sudo bash phase1-network/test.sh          # 7 x PASS, ttl=61, traceroute 4 hops

# 2. Baseline measurements: 3 loss levels x 3 runs + largest packet
sudo bash scripts/run-set.sh none
sudo bash scripts/capture.sh baseline     # captures/baseline-main-link.pcapng

# 3. WireGuard site-to-site + remote access
sudo bash phase2-wireguard/setup.sh
sudo bash phase2-wireguard/test.sh        # 4 x PASS, traceroute 3 hops, wg show
sudo bash scripts/capture.sh wireguard    # outer + inner captures
sudo bash scripts/run-set.sh wireguard

# 4. OpenVPN (rebuild the base network first so WireGuard is gone)
sudo bash phase1-network/setup.sh
sudo bash phase3-openvpn/setup.sh udp && sudo bash scripts/run-set.sh openvpn-udp
sudo bash phase1-network/setup.sh
sudo bash phase3-openvpn/setup.sh tcp && sudo bash scripts/run-set.sh openvpn-tcp

# 5. Graphs and summary table
python3 scripts/plot.py                   # results/*.png, results/summary.md

# Live demo, step by step
sudo bash demo.sh
```

Each run (`scripts/measure.sh`) sets `tc netem` loss on both main router links, sends 20 pings, runs a 10 s iperf3
TCP test from Client A to Client B while sampling whole-machine CPU, and appends one row to `results/results.csv`.

## Results

See [`results/summary.md`](results/summary.md) for the full table and [`REPORT.pdf`](REPORT.pdf) for the analysis.
