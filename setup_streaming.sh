#!/bin/bash
# setup_streaming.sh

AP_SSID="${AP_SSID:-StreamingPi}"
AP_PASSWORD="${AP_PASSWORD:-}"
AP_INTERFACE="${AP_INTERFACE:-wlan0}"
AP_IP="${AP_IP:-192.168.4.1}"

# Install packages
sudo apt update
sudo apt install -y nginx libnginx-mod-rtmp ffmpeg hostapd dnsmasq

# Configure hostapd for access point
sudo tee /etc/hostapd/hostapd.conf > /dev/null <<EOF
interface=${AP_INTERFACE}
driver=nl80211
ssid=${AP_SSID}
hw_mode=g
channel=7
wmm_enabled=0
macaddr_acl=0
auth_algs=1
ignore_broadcast_ssid=0
wpa=2
wpa_passphrase=${AP_PASSWORD}
wpa_key_mgmt=WPA-PSK
rsn_pairwise=CCMP
EOF

# Configure dnsmasq for DHCP and captive portal
sudo tee /etc/dnsmasq.conf > /dev/null <<EOF
interface=${AP_INTERFACE}
dhcp-range=192.168.4.2,192.168.4.20,255.255.255.0,24h
address=/#/${AP_IP}
EOF

# Set static IP for AP interface
sudo tee -a /etc/dhcpcd.conf > /dev/null <<EOF
interface ${AP_INTERFACE}
static ip_address=${AP_IP}/24
nohook wpa_supplicant
EOF

# Configure NGINX
sudo cp /etc/nginx/nginx.conf /etc/nginx/nginx.conf.backup
# Add your nginx config here

# Create directories
sudo mkdir -p /var/www/html/hls
sudo chown -R www-data:www-data /var/www/html

# Enable services
sudo systemctl enable hostapd
sudo systemctl enable dnsmasq
sudo systemctl enable nginx

echo "Setup complete! Reboot to activate access point."