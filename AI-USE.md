# AI-Use Disclosure

**Tool:** Claude Code (Anthropic), used through the Claude desktop app.

## What AI was used for

- **Learning the concepts:** network namespaces, routing tables, ARP and MAC rewriting per hop, TTL and traceroute,
  TCP handshake, protocol layers, encapsulation and MTU. Each concept was checked against live captures on our own
  network.
- **Writing the scripts:** the Bash scripts in `phase1-network/`, `phase2-wireguard/`, `phase3-openvpn/` and `scripts/`
  (topology setup, VPN setup, measurement, packet capture) were written with Claude Code and run on our machine.
- **Documentation:** first drafts of `README.md`, `ARCHITECTURE.md`, the technical report and the viva study guide.

## What the team did

- Chose the topic, the topology, the addressing plan and the experiment design (proposal, 04 Oct 2026).
- Ran the setup and test scripts, read and questioned every step, and verified the outputs.
- All numbers in `results/` and all files in `captures/` come from our own test environment (WSL2 Ubuntu on our
  laptop). No AI output is used as experimental evidence.

## Difference from the proposal

The proposal said AI would be used only for concepts, troubleshooting, wording and script review. Because of time
pressure, we also used it to write the scripts and draft the documents. We record that here so the disclosure is
accurate.
