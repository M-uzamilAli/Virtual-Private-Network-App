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
| 1 | 6 devices, 5 virtual cables | "Our whole network runs on one laptop: two offices, a main router playing the internet, and a remote laptop, joined by virtual cables." |
| 2 | 5 × OK, route with 4 hops, TTL 61 | "Without a VPN every device reaches the next one. The route has 4 hops, and the reply passed 3 routers." |
| 3 | Main router sees 10.10.1.10 → 10.10.2.10, ICMP, 84 bytes | "This is what the internet sees without a VPN: our office addresses and the data, in the clear." |
| 4 | 4 × OK, route with 3 hops, 2 live partners | "Now WireGuard is on. Both offices and the remote laptop reach each other through the tunnel, and the main router has disappeared from the route." |
| 5 | Main router sees 10.0.0.1 → 10.0.0.5, WireGuard, 156 bytes | "The internet now only sees Router A talking to Router B. The same ping grew from 84 to 156 bytes: 72 bytes of wrapper." |
| 6 | 1420 passes, 1500 too big | "Because the cable still carries only 1500 bytes, the tunnel keeps 80 bytes for its wrapper, so the biggest packet is now 1420." |
| 7 | OpenVPN ready after ~2.6 s, 140 bytes | "For comparison, OpenVPN over UDP takes about 2.6 seconds to connect instead of milliseconds, and adds 56 bytes." |
| 8 | OpenVPN-TCP ready, 166 bytes | "OpenVPN can also run over TCP. That wrapper is the heaviest, 82 bytes, and because everything rides one TCP connection, one lost packet delays everything behind it." |
| 9 | Results table | "We ran 36 tests. Every VPN made packets bigger and cut speed by about 80 percent on a clean network. Under 5 percent loss OpenVPN over TCP had 22 ms of delay while the others stayed under 1 ms." |
