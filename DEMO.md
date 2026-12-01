# Demo script (video: 2–3 minutes, viva: about 10 minutes with explanation)

**Record:** open WSL Ubuntu full screen, press **Win + Alt + R** (Xbox Game Bar) to start and stop recording.
Video is saved in `Videos\Captures`. Upload it to Google Drive and share the link.

```bash
cd /mnt/d/active-projects/Virtual-Private-Network-App
sudo bash demo.sh
```

Press Enter after each step. Say the line while the output is on screen.

| Step | On screen | Say |
|---|---|---|
| 1 | 6 namespaces listed | "Our whole network runs on one laptop. Each device is a Linux network namespace and each cable is a virtual veth pair: two offices, a main router as the internet, and a remote user." |
| 2 | 7 × PASS, ttl=61, 4 hops | "Without a VPN every hop answers. TTL arrives as 61: 64 minus 3 routers. Traceroute shows all 4 hops." |
| 3 | 10.10.1.10 > 10.10.2.10 | "This is what the internet sees without a VPN: our private addresses and data in the clear." |
| 4 | 4 × PASS, 3 hops, wg show | "Now WireGuard is on between Router A and Router B, and the remote user joins with 10.100.0.3. The main router has disappeared from the path, and wg show confirms the handshakes." |
| 5 | 10.0.0.1 > 10.0.0.5 UDP 51820 | "With WireGuard the internet only sees Router A talking to Router B on UDP 51820. A 84-byte ping becomes 156 bytes on the wire: that is the overhead we measured." |
| 6 | 1392 fits, 1472 "Frag needed (mtu = 1420)" | "The tunnel MTU is 1420, so the biggest packet shrinks by 80 bytes. A too-big packet with DF set is refused with an ICMP fragmentation-needed message." |
| 7 | "Tunnel up (udp) after ~2.6 s", ping replies, UDP 1194 length 140 | "For comparison we run OpenVPN between the same routers. Its TLS handshake takes about 2.6 seconds over UDP. The internet now sees UDP port 1194, and a ping grows by 56 bytes." |
| 8 | "Tunnel up (tcp) after ~2.6–3.7 s", ping replies, TCP 1194 | "OpenVPN can also run over TCP, for networks that block UDP. Under loss it suffers from TCP inside TCP: in our runs delay jumped to 22 ms at 5% loss, while the UDP tunnels stayed under 1 ms." |
| 9 | results table | "We ran 36 tests: no VPN, WireGuard, OpenVPN over UDP and TCP, each at 0, 2 and 5 percent loss, three runs each. Every VPN cost 56 to 72 bytes per packet, about 80 percent of the speed on a clean link, and 7 to 10 times the delay. WireGuard was ready in under 20 ms, OpenVPN in about 2.6 seconds, and WireGuard stayed stable under loss." |
