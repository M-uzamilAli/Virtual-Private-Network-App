"""Turn results/results.csv into graphs and a summary table (mean and spread over 3 runs).

Usage:  python3 scripts/plot.py
Writes: results/throughput.png, results/rtt.png, results/cpu.png, results/summary.md
"""
import csv
import statistics
from collections import defaultdict
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt

RESULTS = Path(__file__).resolve().parent.parent / "results"
ORDER = ["none", "wireguard", "openvpn-udp", "openvpn-tcp"]
NAMES = {"none": "No VPN", "wireguard": "WireGuard", "openvpn-udp": "OpenVPN-UDP", "openvpn-tcp": "OpenVPN-TCP"}
COLORS = {"none": "#7a8794", "wireguard": "#1f7f49", "openvpn-udp": "#c2621a", "openvpn-tcp": "#7347bd"}
LOSSES = ["0", "2", "5"]
METRICS = ["throughput_mbps", "retransmits", "rtt_avg_ms", "ping_loss_pct", "cpu_pct"]

rows = defaultdict(lambda: defaultdict(list))
with open(RESULTS / "results.csv") as f:
    for r in csv.DictReader(f):
        for m in METRICS:
            if r[m]:
                rows[(r["setup"], r["loss_pct"])][m].append(float(r[m]))

setups = [s for s in ORDER if any((s, l) in rows for l in LOSSES)]


def stat(setup, loss, metric):
    values = rows[(setup, loss)][metric]
    if not values:
        return None, None
    return statistics.mean(values), (statistics.stdev(values) if len(values) > 1 else 0.0)


def grouped_bars(metric, ylabel, filename, log=False, losses=LOSSES):
    fig, ax = plt.subplots(figsize=(8, 4.5))
    width = 0.8 / len(setups)
    for i, s in enumerate(setups):
        means, errs = [], []
        for loss in losses:
            m, e = stat(s, loss, metric)
            means.append(m or 0)
            errs.append(e or 0)
        xs = [j + i * width - 0.4 + width / 2 for j in range(len(losses))]
        bars = ax.bar(xs, means, width, yerr=errs, capsize=3, label=NAMES[s], color=COLORS[s])
        for b, m in zip(bars, means):
            ax.annotate(f"{m:.3g}", (b.get_x() + b.get_width() / 2, b.get_height()),
                        ha="center", va="bottom", fontsize=8, xytext=(0, 2), textcoords="offset points")
    ax.set_xticks(range(len(losses)))
    ax.set_xticklabels([f"{loss}% loss" for loss in losses])
    ax.set_ylabel(ylabel)
    if log:
        ax.set_yscale("log")
    ax.legend(frameon=False)
    ax.spines[["top", "right"]].set_visible(False)
    ax.grid(axis="y", alpha=0.3)
    fig.tight_layout()
    fig.savefig(RESULTS / filename, dpi=150)
    plt.close(fig)


grouped_bars("throughput_mbps", "Throughput (Mbit/s, log scale)", "throughput.png", log=True)
grouped_bars("rtt_avg_ms", "Average ping RTT (ms)", "rtt.png")
grouped_bars("cpu_pct", "Whole-machine CPU during iperf3 (%)", "cpu.png", losses=["0"])

lines = ["| Setup | Loss | Throughput Mbit/s | Retransmits | RTT ms | Ping loss % | CPU % |", "|---|---|---|---|---|---|---|"]
for s in setups:
    for loss in LOSSES:
        cells = []
        for m in METRICS:
            mean, sd = stat(s, loss, m)
            cells.append("–" if mean is None else f"{mean:.3g} ± {sd:.2g}")
        lines.append(f"| {NAMES[s]} | {loss}% | " + " | ".join(cells) + " |")
(RESULTS / "summary.md").write_text("Mean ± standard deviation over 3 runs.\n\n" + "\n".join(lines) + "\n")
print("\n".join(lines))
