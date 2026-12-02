"""Annotated screenshots of the capture evidence (terminal output + notes) -> captures/*.png

Usage (on Windows, needs Edge or Chrome):  python scripts/make-screenshots.py
The terminal text is copied from real runs of scripts/capture.sh, phase*/test.sh and demo.sh step 6.
"""
import html
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "captures"
BROWSER = r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"

SHOTS = {
    "01-baseline-main-link": (
        "Baseline (no VPN): what the main router sees on Link A",
        """$ tshark -r captures/baseline-main-link.pcapng
10.10.1.10  ->  10.10.2.10   ICMP   ip.len 84
10.10.1.10  ->  10.10.2.10   ICMP   ip.len 84
10.10.1.10  ->  10.10.2.10   ICMP   ip.len 1400
10.10.1.10  ->  10.10.2.10   ICMP   ip.len 1400""",
        ["Real office addresses are visible to 'the internet'.",
         "Packet sizes are the original sizes: 84 B and 1400 B."]),
    "02-wireguard-main-link": (
        "WireGuard: the same pings on Link A",
        """$ tshark -r captures/wireguard-main-link.pcapng
10.0.0.1  ->  10.0.0.5   WireGuard   ip.len 176   (handshake initiation)
10.0.0.1  ->  10.0.0.5   WireGuard   ip.len 156   (84 B ping inside)
10.0.0.1  ->  10.0.0.5   WireGuard   ip.len 156
10.0.0.1  ->  10.0.0.5   WireGuard   ip.len 1468  (1400 B ping inside)""",
        ["Only Router A -> Router B over UDP 51820 is visible; inner addresses are encrypted.",
         "Measured overhead: 84 -> 156 B (+72 B, 85.7%) and 1400 -> 1468 B (+68 B, 4.9%).",
         "60 B of headers (IP 20 + UDP 8 + WireGuard 16 + tag 16) + padding to a multiple of 16 B."]),
    "03-wireguard-inside-tunnel": (
        "WireGuard: the same pings captured inside the tunnel (wg0 on Router A)",
        """$ tshark -r captures/wireguard-inside-tunnel.pcapng
10.10.1.10  ->  10.10.2.10   ICMP   ip.len 84
10.10.1.10  ->  10.10.2.10   ICMP   ip.len 84
10.10.1.10  ->  10.10.2.10   ICMP   ip.len 1400
10.10.1.10  ->  10.10.2.10   ICMP   ip.len 1400""",
        ["Inside the tunnel the original packet is unchanged.",
         "Outer size - inner size = the VPN overhead we report."]),
    "04-traceroute-before-after": (
        "Path: baseline vs WireGuard",
        """# baseline (no VPN)
 1  10.10.1.1    Router A
 2  10.0.0.2     Main router
 3  10.0.0.5     Router B
 4  10.10.2.10   Client B          ping reply ttl=61

# WireGuard site-to-site
 1  10.10.1.1    Router A
 2  10.100.0.2   Router B (tunnel address)
 3  10.10.2.10   Client B""",
        ["With the tunnel the main router disappears from the path: it only carries the outer packet.",
         "TTL 61 in the baseline = 64 - 3 routers."]),
    "05-mtu": (
        "MTU: largest packet with DF (don't fragment) set",
        """# results/maxpacket.csv
setup       max_payload_b   max_ip_packet_b
none        1472            1500
wireguard   1392            1420

$ ping -M do -s 1472 10.10.2.10      (with WireGuard)
From 10.10.1.1 icmp_seq=1 Frag needed and DF set (mtu = 1420)""",
        ["The tunnel MTU is 1420 B, so 80 B less fits per packet than on the plain 1500 B link.",
         "Router A answers too-big DF packets with ICMP 'fragmentation needed' (Path MTU Discovery)."]),
    "06-openvpn-udp-main-link": (
        "OpenVPN over UDP: the same pings on Link A",
        """$ tshark -r captures/openvpn-udp-main-link.pcapng
10.0.0.1:1194  ->  10.0.0.5:1194   OpenVPN   ip.len 104   (OpenVPN control packet)
10.0.0.1:1194  ->  10.0.0.5:1194   OpenVPN   ip.len 140   (84 B ping inside)
10.0.0.1:1194  ->  10.0.0.5:1194   OpenVPN   ip.len 140
10.0.0.1:1194  ->  10.0.0.5:1194   OpenVPN   ip.len 1456  (1400 B ping inside)
10.0.0.1:1194  ->  10.0.0.5:1194   OpenVPN   ip.len 1456""",
        ["Only Router A -> Router B on UDP 1194 is visible; the inner packet is encrypted (AES-256-GCM).",
         "Measured overhead: 84 -> 140 B and 1400 -> 1456 B, a constant +56 B (66.7% and 4.0%).",
         "56 B = outer IP 20 + UDP 8 + OpenVPN header and authentication tag 28."]),
    "07-openvpn-tcp-main-link": (
        "OpenVPN over TCP: the same pings on Link A",
        """$ tshark -r captures/openvpn-tcp-main-link.pcapng
10.0.0.1:1194  ->  10.0.0.5   OpenVPN   ip.len 166   (84 B ping inside)
10.0.0.1:1194  ->  10.0.0.5   TCP       ip.len 52    (outer TCP ACK, no data)
10.0.0.1:1194  ->  10.0.0.5   OpenVPN   ip.len 166
10.0.0.1:1194  ->  10.0.0.5   TCP       ip.len 52
10.0.0.1:1194  ->  10.0.0.5   OpenVPN   ip.len 1482  (1400 B ping inside)
10.0.0.1:1194  ->  10.0.0.5   TCP       ip.len 52""",
        ["The tunnel now rides inside one TCP connection on port 1194 (TCP inside TCP).",
         "Measured overhead: 84 -> 166 B and 1400 -> 1482 B, a constant +82 B (97.6% and 5.9%).",
         "82 B = outer IP 20 + TCP 32 (with timestamps) + 2 B length prefix + OpenVPN 28.",
         "The outer TCP also sends its own ACK packets (52 B): extra packets that UDP tunnels do not need."]),
}

PAGE = """<!doctype html><meta charset="utf-8"><style>
body{{margin:0;background:#f5f7fa;font:16px/1.5 Segoe UI,system-ui,sans-serif;color:#17202b}}
.wrap{{padding:24px}} h1{{font-size:20px;margin:0 0 12px}}
pre{{background:#0f141a;color:#d8e2ec;padding:16px 18px;border-radius:8px;font:14px/1.55 Consolas,monospace;margin:0 0 14px;white-space:pre}}
ol{{margin:0;padding-left:22px}} li{{margin:4px 0}} li::marker{{color:#c22f39;font-weight:700}}
</style><div class="wrap"><h1>{title}</h1><pre>{term}</pre><ol>{notes}</ol></div>"""

with tempfile.TemporaryDirectory() as tmp:
    for name, (title, term, notes) in SHOTS.items():
        page = Path(tmp) / f"{name}.html"
        page.write_text(PAGE.format(title=html.escape(title), term=html.escape(term),
                                    notes="".join(f"<li>{html.escape(n)}</li>" for n in notes)), encoding="utf-8")
        lines = term.count("\n") + 1
        height = 120 + lines * 22 + len(notes) * 30
        subprocess.run([BROWSER, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                        f"--window-size=900,{height}", f"--screenshot={OUT / (name + '.png')}", page.as_uri()],
                       capture_output=True, check=False)
        print("wrote", OUT / f"{name}.png")
