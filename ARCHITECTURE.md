# Architecture and Addressing Plan

Everything runs on **one Linux machine** (WSL2 Ubuntu, kernel 6.18). Each device is a
**network namespace** (its own network cards, addresses, routes). Each cable is a **veth pair**.

## Topology

![Lab topology](docs/topology.svg)

Same topology as a Mermaid diagram:

```mermaid
flowchart LR
  CA["Client A<br/>10.10.1.10"] ---|"Office A LAN<br/>10.10.1.0/24"| RA["Router A<br/>VPN gateway A"]
  RA ---|"Link A<br/>10.0.0.0/30"| M["Main router<br/>'the internet'<br/>netem loss"]
  M ---|"Link B<br/>10.0.0.4/30"| RB["Router B<br/>VPN gateway B"]
  RB ---|"Office B LAN<br/>10.10.2.0/24"| CB["Client B<br/>10.10.2.10"]
  RC["Remote client<br/>10.0.0.9"] ---|"Remote link<br/>10.0.0.8/30"| M
  RA <-.->|"site-to-site tunnel<br/>10.100.0.0/24"| RB
  RC -.->|"remote-access tunnel"| RA
```

Solid lines = veth cables. Dashed lines = VPN tunnels (WireGuard, OpenVPN) that run over the cables.

## Devices

| Device (namespace) | Role | Forwarding |
|---|---|---|
| `clientA` | Office A host; sends test traffic (ping, iperf3 client) | off |
| `routerA` | Office A gateway; VPN endpoint A | on |
| `main` | Stands in for the Internet; packet loss injected here with `tc netem` | on |
| `routerB` | Office B gateway; VPN endpoint B | on |
| `clientB` | Office B host; iperf3 server | off |
| `remote` | Remote user laptop; remote-access VPN client | off |

## Addressing plan

| Network | Purpose | Addresses (card name) |
|---|---|---|
| 10.10.1.0/24 | Office A LAN | Client A 10.10.1.10 (`cA-rA`), Router A 10.10.1.1 (`rA-cA`) |
| 10.10.2.0/24 | Office B LAN | Client B 10.10.2.10 (`cB-rB`), Router B 10.10.2.1 (`rB-cB`) |
| 10.0.0.0/30 | Router A – Main router | Router A 10.0.0.1 (`rA-main`), Main 10.0.0.2 (`main-rA`) |
| 10.0.0.4/30 | Router B – Main router | Router B 10.0.0.5 (`rB-main`), Main 10.0.0.6 (`main-rB`) |
| 10.0.0.8/30 | Remote – Main router | Remote 10.0.0.9 (`rem-main`), Main 10.0.0.10 (`main-rem`) |
| 10.100.0.0/24 | VPN tunnel network | Router A 10.100.0.1, Router B 10.100.0.2, Remote 10.100.0.3 (`wg0`) |

All cards MTU 1500, offloading (TSO/GSO/GRO) off so captures show real packet sizes.

## Routing

| Device | Routes |
|---|---|
| Client A | default via 10.10.1.1 |
| Router A | default via 10.0.0.2; with VPN: 10.10.2.0/24 dev wg0 |
| Main router | 10.10.1.0/24 via 10.0.0.1, 10.10.2.0/24 via 10.0.0.5 (baseline only) |
| Router B | default via 10.0.0.6; with VPN: 10.10.1.0/24 dev wg0 |
| Client B | default via 10.10.2.1 |
| Remote | default via 10.0.0.10; with VPN: 10.10.1.0/24 and 10.10.2.0/24 dev wg0 |

## Ports and protocols

| Port | Protocol | Used by |
|---|---|---|
| UDP 51820 | WireGuard | Router A and Router B listen; Remote connects to Router A |
| UDP 1194 / TCP 1194 | OpenVPN | Router A ↔ Router B (comparison runs) |
| TCP 5201 | iperf3 | Client B runs the server; Client A is the client |
| ICMP | ping, traceroute replies | connectivity, RTT, path, max packet size |
| UDP 33434+ | traceroute probes | path discovery |

## Communication flows

**Baseline (no VPN):** Client A → Router A → Main router → Router B → Client B.
The main router sees and forwards the real addresses 10.10.1.10 → 10.10.2.10. `traceroute` shows 4 hops, TTL arrives as 61.

**WireGuard site-to-site:** Client A → Router A → *(encrypt, wrap in UDP 10.0.0.1:51820 → 10.0.0.5:51820)* →
Main router → Router B → *(unwrap, decrypt)* → Client B. The main router only sees Router A → Router B.
`traceroute` shows 3 hops: 10.10.1.1, 10.100.0.2, 10.10.2.10.

**WireGuard remote access:** Remote client (10.100.0.3) → tunnel to Router A → Office A directly, or on through the
Router A ↔ Router B tunnel to Office B.

**What the tunnel wraps, cable by cable** (real captures of one ping):

![Packet layers per cable, no VPN vs WireGuard](docs/packet-wrapping.svg)

**Measured encapsulation (from captures):**

| Original IP packet | On the main router link with WireGuard | Overhead |
|---|---|---|
| 84 B (ping) | 156 B | +72 B (85.7%) |
| 1400 B | 1468 B | +68 B (4.9%) |
| 84 B (OpenVPN-UDP) | 140 B | +56 B (66.7%) |
| 1400 B (OpenVPN-UDP) | 1456 B | +56 B (4.0%) |
| 84 B (OpenVPN-TCP) | 166 B | +82 B (97.6%) |
| 1400 B (OpenVPN-TCP) | 1482 B | +82 B (5.9%) |

WireGuard adds 20 B outer IP + 8 B UDP + 16 B WireGuard header + 16 B auth tag = 60 B, and pads the inner packet
up to a multiple of 16 B, which explains the extra 8–12 B.
