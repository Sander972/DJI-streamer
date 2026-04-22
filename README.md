# DJI Streamer

![DJI Streamer Icon](drone-streamer-icon.png)

Turn a Raspberry Pi into a plug-and-play WiFi hub for your DJI drone's live feed. Viewers connect to the Pi's WiFi and watch in any browser — no internet, no cloud, no subscription.

## What It Does

- **Receive RTMP** from your DJI remote's OcuSync HD transmission
- **Stream HLS** to any device on the local WiFi network (phones, tablets, laptops)
- **Automatic portal** — connect to the Pi's WiFi and the stream loads instantly
- **Low latency** — ~3–5 seconds from camera to screen

## Architecture

```
┌─────────────┐
│ DJI Remote  │
└──────┬──────┘
       │ RTMP
       │ (port 1935)
       ▼
┌──────────────────────────────────┐
│       Raspberry Pi                │
│  ┌────────────────────────────┐   │
│  │  nginx-rtmp module         │   │
│  │  + hostapd (WiFi AP)       │   │
│  │  + dnsmasq (DHCP/DNS)      │   │
│  └────────┬───────────────────┘   │
│           │ HLS segments           │
│           ▼                        │
│  /var/www/html/hls/stream.m3u8     │
└───────────┬────────────────────────┘
            │ HTTP (port 80)
            ▼
┌──────────────────────────────┐
│ Connected WiFi Client        │
│ Browser → http://192.168.4.1 │
│ Plays stream in hls.js       │
└──────────────────────────────┘
```

## Hardware Requirements

| Pi Model | Viewers | RAM | CPU | Notes |
|----------|---------|-----|-----|-------|
| Pi Zero W | 1–2 | 512 MB | Single-core | Works, ~100% CPU at 720p |
| Pi 3B+ | 3–5 | 1 GB | Quad-core | Comfortable |
| Pi 4 (2GB+) | 10+ | 2 GB+ | Quad-core | Smooth, hardware H.264 possible |
| Pi 5 | 20+ | 4–8 GB | Quad-core | Excellent; future WebRTC support |

**Wireless:** Any Pi with onboard WiFi (built-in on Pi 3/4/5; USB dongle on Pi Zero).

## Quick Start — 5 Minutes

### Prerequisites

1. **Raspberry Pi** running **Raspberry Pi OS Lite** (Bookworm or Bullseye)
2. **Internet connection** during setup (for apt packages)
3. **SSH access** or console

### Install

```bash
# 1. Clone or download this repo
cd /home/pi
git clone https://github.com/yourusername/dji-streamer.git
cd dji-streamer

# 2. Set your WiFi password (required!)
export AP_PASSWORD="YourPassword123"

# 3. Run setup
sudo -E ./complete-setup.sh

# 4. Reboot
sudo reboot
```

That's it! After reboot:
- Look for `DjiStreaming` WiFi network
- Connect with your password
- Open browser to `http://192.168.4.1`
- Configure your DJI remote to stream to `rtmp://192.168.4.1:1935/live/stream`

### Configuration

To change WiFi SSID or use different interface:

```bash
export AP_SSID="MyDrone"
export AP_PASSWORD="MyPassword123"
export AP_INTERFACE="wlan0"
export AP_IP="192.168.4.1"
sudo -E ./complete-setup.sh
```

## Documentation

- **[docs/TECHNICAL.md](docs/TECHNICAL.md)** — In-depth guide covering:
  - Architecture and component responsibilities
  - HLS tuning for latency vs. stability
  - Captive portal mechanics
  - Troubleshooting & debugging
  - Security notes
  - Adapting to other RTMP sources (OBS, GoPro, etc.)
  - Future roadmap (WebRTC, ABR)

## Scripts

- **`complete-setup.sh`** — Full setup (packages, configs, services, firewall)
- **`setup_streaming.sh`** — Alternative simpler setup (manual nginx config needed)
- **`fix-dhcp.sh`** — Repair DHCP/DNS issues
- **`force-ap.sh`** — Force WiFi reset and AP mode
- **`diagnose-dhcp.sh`** — Debug DHCP/DNS connectivity

## Customization

### Change WiFi Channel

Edit `/etc/hostapd/hostapd.conf`:
```bash
channel=6  # Default is 7; try 1, 6, 11 for US/EU
```

### Reduce Latency

Edit `/etc/nginx/nginx.conf` (rtmp block):
```nginx
hls_fragment 0.5;      # Smaller = lower latency (may stutter on poor WiFi)
hls_playlist_length 3; # Fewer segments in buffer
```

And update hls.js config in `/var/www/html/stream.html`:
```javascript
backBufferLength: 2,      // Smaller buffer
liveMaxLatencyDurationCount: 2,
```

### Increase Stability (at cost of latency)

Increase both `hls_fragment` and `backBufferLength` values.

## Troubleshooting

**"WiFi network doesn't appear"**
```bash
sudo ./force-ap.sh
sudo systemctl status hostapd
sudo journalctl -u hostapd -n 10
```

**"Connected but no stream"**
```bash
# Check DHCP
sudo systemctl status dnsmasq
sudo ./diagnose-dhcp.sh

# Check nginx/RTMP
sudo systemctl status nginx
sudo netstat -tulpn | grep 1935
```

**"Stream stutters or drops"**
- See section 5 of [docs/TECHNICAL.md](docs/TECHNICAL.md) for HLS tuning
- Check WiFi interference (change channel)
- Monitor CPU: `top` (Pi Zero may be at 100% with 2+ viewers)

## Security

- **WPA2-CCMP only** — No WEP/TKIP; older devices won't connect
- **LAN-only by default** — Stream visible only to devices on the Pi's WiFi
- **No TLS** — OK for trusted networks; use VPN for untrusted networks
- **No user authentication** — Anyone on the WiFi can view the stream

**Recommendations:**
- Change `AP_SSID` to something unique (not "DjiStreaming")
- Use a strong `AP_PASSWORD` (12+ chars, mixed case + numbers + symbols)
- Keep Pi's SSH port closed (or restrict to eth0)

See [docs/TECHNICAL.md](docs/TECHNICAL.md) section 10 for more.

## Tested Platforms

- ✅ DJI Mini 2 

Any RTMP source works; see [docs/TECHNICAL.md](docs/TECHNICAL.md) section 11.

## License

GNU General Public License v3.0 — See [LICENSE](LICENSE) for details.

This project is **free and open-source**. You're welcome to use, modify, and share it.

---

**Need help?** Check [docs/TECHNICAL.md](docs/TECHNICAL.md) for in-depth troubleshooting and architectural details.