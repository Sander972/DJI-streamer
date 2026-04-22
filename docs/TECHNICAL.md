# DJI Streamer — Technical Reference

## 1. Architecture Overview

DJI Streamer turns a Raspberry Pi into a standalone streaming server that receives RTMP video from a DJI remote's OcuSync HD transmission and converts it to HLS for viewing on any connected device's web browser.

### Component Responsibilities

```
DJI Remote --RTMP--> nginx-rtmp (port 1935)
                         ↓
                    HLS segments → /var/www/html/hls
                         ↓
            nginx web server (port 80)
                         ↓
            Captive portal + browser player
                    (hls.js playback)
                         ↓
         Any connected WiFi client sees the stream
```

**Core services:**
- **hostapd** — Creates the WiFi access point (AP mode on wlan0)
- **dnsmasq** — DHCP server + DNS spoofing (captive portal)
- **nginx with rtmp module** — RTMP ingest + HLS packaging + HTTP web server
- **streaming-portal.service** — systemd service for automatic startup

---

## 2. Software Stack Rationale

### Why NGINX-RTMP?

1. **Performance**: NGINX-RTMP is highly optimized for the Raspberry Pi Zero's constrained resources (512 MB RAM, single-core CPU).
2. **Low Latency**: HLS provides reasonable latency (3–30 seconds depending on tuning); better than DASH, simpler than WebRTC.
3. **Compatibility**: Works natively in Safari, Chrome, Firefox, and Edge on desktop, mobile, and tablet.
4. **Scalability**: Handles 10–20+ concurrent viewers on Pi 4/5 (1–2 on Pi Zero W).
5. **Reliability**: NGINX is battle-tested and widely deployed in production.

### Why Not Alternatives?

- **FFmpeg + custom HTTP server** — High CPU usage, difficult scaling.
- **WebRTC (Janus Gateway)** — Sub-second latency but 2–3x resource overhead; overkill for most use cases.
- **Simple HLS recording** — No live ingest capability; requires external encoder.

---

## 3. End-to-End Data Flow

### Ingest Phase (DJI → Pi)

1. **DJI app connects** to the Pi's WiFi SSID (e.g., `DjiStreaming`).
2. **DJI streams RTMP** to `rtmp://192.168.4.1:1935/live/stream`.
3. **nginx-rtmp module** receives the RTMP stream on port 1935.
4. **Real-time HLS packaging** → Generates `.m3u8` playlist + `.ts` (MPEG-2 TS) segments (~1 second each).
5. **Segments written to disk** at `/var/www/html/hls/stream/`.

### Playback Phase (Pi → Client Browser)

1. **Client connects** to the Pi's WiFi.
2. **Captive portal** intercepts HTTP requests, redirects non-HTTPS to `/stream`.
3. **Browser loads** `http://192.168.4.1/stream` → `stream.html`.
4. **hls.js player** requests `/hls/stream.m3u8`.
5. **nginx serves** the manifest and `.ts` segments.
6. **Video plays** in the `<video>` tag (native HLS in Safari, hls.js polyfill elsewhere).

---

## 4. Configuration Reference

All configuration is driven by environment variables, making it easy to adapt to different hardware or networks.

### Environment Variables

| Variable | Default | Example | Notes |
|----------|---------|---------|-------|
| `AP_SSID` | `DjiStreaming` | `MyDrone` | WiFi network name visible to clients |
| `AP_PASSWORD` | (required) | `MySecure123` | Min 8 chars; must be set before running setup |
| `AP_INTERFACE` | `wlan0` | `wlan0` | Wireless interface name |
| `AP_IP` | `192.168.4.1` | `10.0.0.1` | Pi's IP on the AP network |
| `DHCP_RANGE` | `192.168.4.2,192.168.4.20` | `10.0.0.10,10.0.0.100` | DHCP client pool |

### Setting Variables

```bash
export AP_SSID="MyDrone"
export AP_PASSWORD="MyPassword123"
export AP_INTERFACE="wlan0"
sudo -E ./complete-setup.sh
```

Or inline:
```bash
sudo AP_SSID="MyDrone" AP_PASSWORD="MyPassword123" ./complete-setup.sh
```

### Key Configuration Files

**`/etc/hostapd/hostapd.conf`** (WiFi access point)
- Generated from `assets/hostapd.conf.tpl`
- Controls SSID, channel, security (WPA2-CCMP)

**`/etc/dnsmasq.conf`** (DHCP + DNS)
- Generated from `assets/dnsmasq.conf.tpl`
- DHCP range, gateway, DNS spoofing

**`/etc/nginx/nginx.conf`** (web + RTMP)
- Copied from `assets/nginx.conf.tpl`
- RTMP ingest on port 1935; HTTP on port 80

**`/etc/systemd/system/streaming-portal.service`** (boot service)
- Starts all services automatically on reboot

---

## 5. HLS Tuning — Latency vs. Stability

HLS latency is a tradeoff between **how fast video reaches the client** (glass-to-glass latency) and **how stable the playback** is (buffer strategy).

### Key Parameters

| Parameter | Value | Impact | Notes |
|-----------|-------|--------|-------|
| `hls_fragment` | `1` sec | Segment duration; smaller = lower latency | Can cause buffering if network is unstable |
| `hls_playlist_length` | `6` segments | Playlist contains last N segments | 1s × 6 = ~6s total content in playlist |
| `backBufferLength` (hls.js) | `4` seconds | Max client-side buffer | Lower = less delay, more rebuffering risk |
| `liveSyncDurationCount` | `1` | Sync to nearest segment boundary | Keeps player aligned with real time |
| `liveMaxLatencyDurationCount` | `3` | Max allowed drift from live | If client falls behind 3 segments, skip ahead |

### Current Tuning (balanced, ~3–5s latency)

```nginx
hls_fragment 1;
hls_playlist_length 6;
```

```javascript
lowLatencyMode: true,
liveSyncDurationCount: 1,
liveMaxLatencyDurationCount: 3,
maxBufferLength: 6,
backBufferLength: 4,
```

### For Ultra-Low Latency (~1s)

Reduce `hls_fragment` to `0.5` and `backBufferLength` to `2`; may cause rebuffering on high-latency networks.

### For Stability (better on lossy networks)

Increase `hls_playlist_length` to `10` and `backBufferLength` to `8`; adds 5–10s latency.

---

## 6. Captive Portal Mechanics

A **captive portal** intercepts HTTP requests and redirects unauthenticated clients to a login/splash page. DJI Streamer uses a transparent redirect—no login, just automatic redirection to the stream.

### How It Works

1. **dnsmasq spoof** — `address=/#/192.168.4.1` redirects *all* DNS queries to the Pi.
2. **Client device** connects, requests its usual portal detection endpoint:
   - Android: `http://captive.apple.com/generate_204` (or others)
   - iOS: `http://captive.apple.com/hotspot-detect.html`
   - Windows: `http://www.msftconnecttest.com/connecttest.txt`
3. **nginx intercepts** all HTTP requests and redirects non-`/stream` paths to `/stream`.
4. **Browser auto-discovers** the portal and shows the stream page to the user.

### Supported Detection Endpoints (handled by nginx)

```
/generate_204, /gen_204      → 204 No Content (Android, Chrome)
/hotspot-detect.html         → 301 to /stream (iOS)
/connectivity-check.html     → 301 to /stream (Chrome, Windows)
/check_network_status.txt    → 301 to /stream (Android)
/ncsi.txt                    → 301 to /stream (Windows 10/11)
```

All other paths → 301 redirect to `/stream`.

---

## 7. Firewall / iptables

The Pi bridges WLAN (AP) ↔ ETH (internet). IP forwarding and NAT rules allow clients to reach external networks if desired (optional).

### Current Rules

```bash
net.ipv4.ip_forward=1  # Allow traffic forwarding
iptables -t nat -A POSTROUTING -o eth0 -j MASQUERADE
iptables -A FORWARD -i eth0 -o wlan0 -m state --state RELATED,ESTABLISHED -j ACCEPT
iptables -A FORWARD -i wlan0 -o eth0 -j ACCEPT
```

**Effect:**
- WLAN clients (wlan0) can reach external internet via eth0.
- Inbound connections to the Pi are restricted to established/related flows.

### For AP-Only (No Internet Passthrough)

Remove or don't apply the `MASQUERADE` and `FORWARD` rules. Clients will see no external connectivity but can still stream.

---

## 8. Boot Sequence

**systemd service:** `/etc/systemd/system/streaming-portal.service`

```
↓ System boot
↓ systemd targets multi-user.target
↓ streaming-portal.service starts
  → /usr/local/bin/start-streaming-portal.sh
    → ip addr add 192.168.4.1/24 dev wlan0
    → systemctl start {hostapd, dnsmasq, nginx}
    → iptables-restore < /etc/iptables/rules.v4
    → "Streaming portal started successfully!"
↓ ~20 seconds: AP is visible, clients can connect and view stream
```

**Auto-start services:** `hostapd`, `dnsmasq`, `nginx` all have `[Install] WantedBy=multi-user.target`.

---

## 9. Troubleshooting

### Problem: WiFi AP doesn't appear

1. Check hostapd is running:
   ```bash
   sudo systemctl status hostapd
   sudo journalctl -u hostapd -n 10
   ```
2. Verify interface is up:
   ```bash
   ip link show wlan0
   ```
3. Force restart:
   ```bash
   sudo ./force-ap.sh
   ```

### Problem: Clients connect but no stream

1. Check dnsmasq is running:
   ```bash
   sudo systemctl status dnsmasq
   ```
2. Verify DHCP is assigning IPs:
   ```bash
   cat /var/log/dnsmasq.log
   ```
3. Run diagnostics:
   ```bash
   sudo ./diagnose-dhcp.sh
   ```

### Problem: RTMP ingest not working

1. Verify nginx has rtmp module:
   ```bash
   nginx -V 2>&1 | grep rtmp
   ```
2. Check if DJI can reach port 1935:
   ```bash
   sudo netstat -tulpn | grep 1935
   ```
3. Test RTMP ingest with `ffmpeg`:
   ```bash
   ffmpeg -f lavfi -i testsrc=size=320x240:duration=10 -f lavfi -i sine=frequency=1000:duration=10 \
     -vcodec libx264 -preset ultrafast -acodec aac -f flv rtmp://192.168.4.1:1935/live/stream
   ```

### Problem: Stream stutters or drops

- **Low latency tuning**: See section 5. Reduce `backBufferLength`, increase `hls_fragment` if unstable.
- **WLAN interference**: Change channel in `hostapd.conf` (default 7; try 1, 6, 11).
- **CPU overload**: Monitor with `top` during streaming; Pi Zero may struggle with 2+ concurrent viewers.

---

## 10. Security Notes

### WiFi Security

- **WPA2-CCMP only** — No WEP, no TKIP. Older devices won't connect.
- **Password enforcement** — `AP_PASSWORD` must be set; no default.
- **LAN threat model** — Assumes adversaries are *outside* the local network. Anyone on the WiFi can:
  - Access the stream (no authentication on `/stream`).
  - Connect to http port 80 and port 1935.

### Network Exposure

| Port | Service | Accessible From | Risk |
|------|---------|-----------------|------|
| 80 | HTTP (nginx) | WiFi clients only | Low (LAN only) |
| 1935 | RTMP (nginx-rtmp) | WiFi clients (broadcast range) | Low (RTMP is append-only) |
| 53 | DNS (dnsmasq) | WiFi clients only | Medium (DNS spoofing for captive portal) |
| 67 | DHCP (dnsmasq) | WiFi clients only | Low (standard DHCP) |
| 22 | SSH | eth0 (if enabled) | Medium (depends on eth0 network) |

### Recommendations

- **Change default SSID** — Use a unique identifier instead of `DjiStreaming`.
- **Change AP_PASSWORD** — Use a strong password (12+ chars, mix of upper/lower/digits/symbols).
- **Disable SSH** if not needed: `sudo systemctl disable ssh`.
- **No TLS** — HTTP only. Acceptable on a private LAN; if streaming over internet, use a VPN or reverse proxy with SSL.

---

## 11. Adapting to Other RTMP Sources

DJI Streamer works with any RTMP source: OBS, GoPro, IP cameras, etc.

### OBS Streaming

1. In OBS **Settings → Stream**, set:
   - Service: Custom
   - Server: `rtmp://192.168.4.1:1935/live`
   - Stream Key: `stream`
2. Click **Start Streaming**.
3. Browser: open `http://192.168.4.1/stream`.

### FFmpeg

```bash
ffmpeg -i input.mp4 -c:v libx264 -preset ultrafast -c:a aac \
  -f flv rtmp://192.168.4.1:1935/live/stream
```

### GoPro / IP Camera

- Set RTMP endpoint in camera settings to `rtmp://192.168.4.1:1935/live/stream`.
- Note: Some cameras hard-code RTMP server settings; may not be possible without firmware modification.

---

## 12. Future Roadmap

### WebRTC Support (~1s Glass-to-Glass Latency)

Replace nginx-rtmp + HLS with:
- **mediamtx** — RTMP → WebRTC converter (lighter than Janus, Pi-friendly).
- **Simple browser peer connection** — `RTCPeerConnection` for sub-second streams.

Requires: Pi 4/5 (Pi Zero too slow), additional libraries.

### Adaptive Bitrate (ABR) for Pi 4/5

Encode multiple HLS variants (360p @500kbps, 720p @2Mbps) using:
- **h264_v4l2m2m** — Hardware H.264 on Pi 4/5 (if supported).
- **nginx-rtmp hls_variant** — Automatically switch quality based on client bandwidth.

Requires: Hardware encoder support, 2GB+ RAM.

---

## References

- [NGINX RTMP Module](https://github.com/arut/nginx-rtmp-module)
- [dnsmasq Manual](http://www.thekelleys.org.uk/dnsmasq/docs/dnsmasq-man.html)
- [hostapd](https://w1.fi/hostapd/)
- [hls.js Documentation](https://github.com/video-dev/hls.js/wiki)
- [RFC 8216 — HTTP Live Streaming](https://tools.ietf.org/html/rfc8216)
