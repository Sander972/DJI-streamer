#!/bin/bash

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

AP_SSID="${AP_SSID:-StreamingPi}"
AP_PASSWORD="${AP_PASSWORD:-}"
AP_INTERFACE="${AP_INTERFACE:-wlan0}"
AP_IP="${AP_IP:-192.168.4.1}"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}     Complete WiFi Reset Script        ${NC}"
echo -e "${BLUE}   Switching to Access Point Mode      ${NC}"
echo -e "${BLUE}========================================${NC}"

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
        # Don't exit on failure for some commands as they might not be critical
    fi
}

echo -e "${YELLOW}Step 1: Stopping all WiFi and networking services...${NC}"
systemctl stop wpa_supplicant
check_status "wpa_supplicant stopped"

systemctl stop hostapd
check_status "hostapd stopped"

systemctl stop dnsmasq
check_status "dnsmasq stopped"

systemctl stop dhcpcd
check_status "dhcpcd stopped"

echo -e "${YELLOW}Step 2: Disabling client WiFi services...${NC}"
systemctl disable wpa_supplicant
check_status "wpa_supplicant disabled"

systemctl mask wpa_supplicant
check_status "wpa_supplicant masked"

echo -e "${YELLOW}Step 3: Removing WiFi client configurations...${NC}"
# Backup existing configurations
if [ -f /etc/wpa_supplicant/wpa_supplicant.conf ]; then
    cp /etc/wpa_supplicant/wpa_supplicant.conf /etc/wpa_supplicant/wpa_supplicant.conf.backup.$(date +%Y%m%d_%H%M%S)
    check_status "WiFi config backed up"
fi

# Remove WiFi client configuration
rm -f /etc/wpa_supplicant/wpa_supplicant.conf
check_status "WiFi client config removed"

echo -e "${YELLOW}Step 4: Bringing down and up the wireless interface...${NC}"
ip link set $AP_INTERFACE down
sleep 2
ip link set $AP_INTERFACE up
sleep 2
check_status "Interface reset"

echo -e "${YELLOW}Step 5: Flushing existing IP addresses...${NC}"
ip addr flush dev $AP_INTERFACE
check_status "IP addresses flushed"

echo -e "${YELLOW}Step 6: Killing any remaining WiFi processes...${NC}"
pkill -f wpa_supplicant 2>/dev/null
pkill -f hostapd 2>/dev/null
pkill -f dnsmasq 2>/dev/null
check_status "Processes killed"

echo -e "${YELLOW}Step 7: Restarting dhcpcd with AP configuration...${NC}"
systemctl start dhcpcd
sleep 3
check_status "dhcpcd restarted"

echo -e "${YELLOW}Step 8: Starting Access Point services...${NC}"
systemctl start hostapd
sleep 3
check_status "hostapd started"

systemctl start dnsmasq
sleep 2
check_status "dnsmasq started"

systemctl start nginx
check_status "nginx started"

echo -e "${YELLOW}Step 9: Configuring static IP for Access Point...${NC}"
ip addr add ${AP_IP}/24 dev $AP_INTERFACE 2>/dev/null
check_status "Static IP configured"

echo -e "${YELLOW}Step 10: Applying firewall rules...${NC}"
if [ -f /etc/iptables/rules.v4 ]; then
    iptables-restore < /etc/iptables/rules.v4
    check_status "Firewall rules applied"
else
    echo -e "${YELLOW}No firewall rules found, skipping...${NC}"
fi

echo -e "${YELLOW}Step 11: Checking final status...${NC}"
sleep 3

# Check interface status
echo -e "${BLUE}Interface status:${NC}"
iwconfig $AP_INTERFACE 2>/dev/null | head -2

# Check if AP is broadcasting
echo -e "${BLUE}Scanning for our Access Point:${NC}"
timeout 10 iwlist scan 2>/dev/null | grep -i "streaming\|dji\|${AP_SSID}" || echo "AP scan timeout or not found yet"

# Check services
echo -e "${BLUE}Service Status:${NC}"
systemctl is-active hostapd | sed 's/^/hostapd: /'
systemctl is-active dnsmasq | sed 's/^/dnsmasq: /'
systemctl is-active nginx | sed 's/^/nginx: /'

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}    WiFi Reset Complete!               ${NC}"
echo -e "${GREEN}========================================${NC}"
echo -e "${YELLOW}Configuration:${NC}"
echo -e "WiFi SSID: ${GREEN}${AP_SSID}${NC}"
echo -e "WiFi Password: ${GREEN}(as configured)${NC}"
echo -e "Pi IP Address: ${GREEN}${AP_IP}${NC}"
echo -e "RTMP URL: ${GREEN}rtmp://${AP_IP}:1935/live/stream${NC}"
echo ""
echo -e "${YELLOW}What to do next:${NC}"
echo "1. Wait 30 seconds for services to fully start"
echo "2. Look for '${AP_SSID}' WiFi network on your devices"
echo "3. Connect with your configured password"
echo "4. Configure your DJI app with RTMP URL: rtmp://${AP_IP}:1935/live/stream"
echo ""
echo -e "${BLUE}If the WiFi network doesn't appear, try:${NC}"
echo -e "${GREEN}sudo systemctl restart hostapd${NC}"
echo -e "${GREEN}sudo systemctl status hostapd${NC}"