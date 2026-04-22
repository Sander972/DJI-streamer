#!/bin/bash

# Script directory for asset files
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration variables
AP_SSID="${AP_SSID:-DjiStreaming}"
AP_PASSWORD="${AP_PASSWORD:-}"
if [[ -z "$AP_PASSWORD" || ${#AP_PASSWORD} -lt 8 ]]; then
    echo -e "${RED}ERROR: Set AP_PASSWORD env var (min 8 chars) before running this script.${NC}"
    exit 1
fi
AP_INTERFACE="${AP_INTERFACE:-wlan0}"
AP_IP="${AP_IP:-192.168.4.1}"
DHCP_RANGE="${DHCP_RANGE:-192.168.4.2,192.168.4.20}"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Raspberry Pi Zero Streaming Portal  ${NC}"
echo -e "${GREEN}  Access Point & Captive Portal Setup ${NC}"
echo -e "${GREEN}========================================${NC}"

# Check if running as root
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}This script must be run as root (use sudo)${NC}"
   exit 1
fi

# Function to check if command succeeded
check_status() {
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ $1${NC}"
    else
        echo -e "${RED}✗ $1 failed${NC}"
        exit 1
    fi
}

# Update system
echo -e "${YELLOW}Updating system packages...${NC}"
apt update && apt upgrade -y
check_status "System update"

# Install required packages
echo -e "${YELLOW}Installing required packages...${NC}"
apt install -y hostapd dnsmasq nginx-full libnginx-mod-rtmp iptables-persistent
check_status "Package installation"

# Stop services to configure them
echo -e "${YELLOW}Stopping services for configuration...${NC}"
systemctl stop hostapd
systemctl stop dnsmasq
systemctl stop nginx

# Configure hostapd
echo -e "${YELLOW}Configuring hostapd...${NC}"
envsubst < "$SCRIPT_DIR/assets/hostapd.conf.tpl" > /etc/hostapd/hostapd.conf
check_status "hostapd configuration"

# Configure hostapd daemon
echo 'DAEMON_CONF="/etc/hostapd/hostapd.conf"' > /etc/default/hostapd
check_status "hostapd daemon configuration"

# Configure dnsmasq
echo -e "${YELLOW}Configuring dnsmasq...${NC}"
cp /etc/dnsmasq.conf /etc/dnsmasq.conf.backup
envsubst < "$SCRIPT_DIR/assets/dnsmasq.conf.tpl" > /etc/dnsmasq.conf
check_status "dnsmasq configuration"

# Configure static IP for AP interface
echo -e "${YELLOW}Configuring static IP...${NC}"
cat >> /etc/dhcpcd.conf << EOF

# Static IP configuration for Access Point
interface ${AP_INTERFACE}
static ip_address=${AP_IP}/24
nohook wpa_supplicant
EOF
check_status "Static IP configuration"

# Configure Nginx for RTMP and captive portal
echo -e "${YELLOW}Configuring Nginx...${NC}"
cp "$SCRIPT_DIR/assets/nginx.conf.tpl" /etc/nginx/nginx.conf
check_status "Nginx configuration"

# Create HLS directory
echo -e "${YELLOW}Creating directories...${NC}"
mkdir -p /var/www/html/hls
chown -R www-data:www-data /var/www/html/hls
chmod 755 /var/www/html/hls
check_status "HLS directory creation"

# Create the streaming HTML page
echo -e "${YELLOW}Creating streaming page...${NC}"
cp "$SCRIPT_DIR/assets/stream.html" /var/www/html/stream.html
check_status "Streaming page creation"

# Configure IP forwarding and iptables
echo -e "${YELLOW}Configuring IP forwarding and firewall...${NC}"
echo 'net.ipv4.ip_forward=1' >> /etc/sysctl.conf

# Create iptables rules
iptables -t nat -A POSTROUTING -o eth0 -j MASQUERADE
iptables -A FORWARD -i eth0 -o wlan0 -m state --state RELATED,ESTABLISHED -j ACCEPT
iptables -A FORWARD -i wlan0 -o eth0 -j ACCEPT

# Save iptables rules
iptables-save > /etc/iptables/rules.v4
check_status "Firewall configuration"

# Create startup script
echo -e "${YELLOW}Creating startup service...${NC}"
cat > /usr/local/bin/start-streaming-portal.sh << EOF
#!/bin/bash
# Configure network interface
ip addr add ${AP_IP}/24 dev ${INTERFACE} 2>/dev/null || true

# Start services
systemctl start hostapd
systemctl start dnsmasq  
systemctl start nginx

# Apply iptables rules
iptables-restore < /etc/iptables/rules.v4

echo "Streaming portal started successfully!"
echo "SSID: ${AP_SSID}"
echo "Password: (as configured)"
echo "RTMP URL: rtmp://${AP_IP}:1935/live/stream"
EOF

chmod +x /usr/local/bin/start-streaming-portal.sh
check_status "Startup script creation"

# Create systemd service
cat > /etc/systemd/system/streaming-portal.service << EOF
[Unit]
Description=DJI Streaming Portal
After=network.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/start-streaming-portal.sh
RemainAfterExit=yes
StandardOutput=journal

[Install]
WantedBy=multi-user.target
EOF

# Enable services
echo -e "${YELLOW}Enabling services...${NC}"
systemctl daemon-reload
systemctl enable streaming-portal.service
systemctl enable hostapd
systemctl enable dnsmasq
systemctl enable nginx
check_status "Service enablement"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Setup completed successfully!       ${NC}"
echo -e "${GREEN}========================================${NC}"
echo -e "${YELLOW}Configuration Details:${NC}"
echo -e "WiFi SSID: ${GREEN}${AP_SSID}${NC}"
echo -e "WiFi Password: ${GREEN}(as configured)${NC}"
echo -e "Pi IP Address: ${GREEN}${AP_IP}${NC}"
echo -e "RTMP URL: ${GREEN}rtmp://${AP_IP}:1935/live/stream${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "1. Reboot your Raspberry Pi: ${GREEN}sudo reboot${NC}"
echo "2. Connect your DJI remote to WiFi '${AP_SSID}'"
echo "3. Configure DJI app with RTMP URL: rtmp://${AP_IP}:1935/live/stream"
echo "4. Connect any device to '${AP_SSID}' to view the stream"
echo ""
echo -e "${GREEN}The system will start automatically on boot!${NC}"