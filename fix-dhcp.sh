#!/bin/bash

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

AP_SSID="${AP_SSID:-StreamingPi}"
AP_PASSWORD="${AP_PASSWORD:-}"
AP_INTERFACE="${AP_INTERFACE:-wlan0}"
AP_IP="${AP_IP:-192.168.4.1}"

echo -e "${YELLOW}=== Fixing DHCP Server Issue ===${NC}"

# Check if running as root
if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}This script must be run as root (use sudo)${NC}"
   exit 1
fi

echo -e "${YELLOW}Step 1: Stopping services...${NC}"
systemctl stop dnsmasq
systemctl stop hostapd

echo -e "${YELLOW}Step 2: Configuring interface properly...${NC}"
# Ensure interface is up and has correct IP
ip link set $AP_INTERFACE up
ip addr flush dev $AP_INTERFACE
ip addr add ${AP_IP}/24 dev $AP_INTERFACE

echo -e "${YELLOW}Step 3: Fixing dnsmasq configuration...${NC}"
# Create a clean dnsmasq config
cat > /etc/dnsmasq.conf << EOF
# Interface configuration
interface=$AP_INTERFACE
bind-interfaces
except-interface=lo

# DHCP configuration
dhcp-range=192.168.4.10,192.168.4.50,255.255.255.0,24h
dhcp-option=option:router,$AP_IP
dhcp-option=option:dns-server,$AP_IP
dhcp-option=option:domain-name,local

# DNS configuration - captive portal
address=/#/$AP_IP

# Logging for debugging
log-queries
log-dhcp

# Don't read system files
no-resolv
no-hosts

# Cache settings
cache-size=1000
neg-ttl=60

# Disable IPv6
dhcp-option=option6:dns-server,::1
EOF

echo -e "${YELLOW}Step 4: Creating resolv.conf for dnsmasq...${NC}"
echo "nameserver 8.8.8.8" > /etc/resolv.dnsmasq
echo "nameserver 8.8.4.4" >> /etc/resolv.dnsmasq

echo -e "${YELLOW}Step 5: Fixing hostapd configuration...${NC}"
cat > /etc/hostapd/hostapd.conf << EOF
interface=$AP_INTERFACE
driver=nl80211
ssid=$AP_SSID
hw_mode=g
channel=6
wmm_enabled=0
macaddr_acl=0
auth_algs=1
ignore_broadcast_ssid=0
wpa=2
wpa_passphrase=$AP_PASSWORD
wpa_key_mgmt=WPA-PSK
rsn_pairwise=CCMP
EOF

echo -e "${YELLOW}Step 6: Ensuring dhcpcd doesn't interfere...${NC}"
# Stop dhcpcd from managing AP interface
cat >> /etc/dhcpcd.conf << EOF

# Static configuration for AP mode
interface $AP_INTERFACE
static ip_address=${AP_IP}/24
nohook wpa_supplicant
EOF

# Restart dhcpcd to apply changes
systemctl restart dhcpcd
sleep 2

echo -e "${YELLOW}Step 7: Starting hostapd...${NC}"
systemctl start hostapd
sleep 3

if systemctl is-active --quiet hostapd; then
    echo -e "${GREEN}✓ hostapd started successfully${NC}"
else
    echo -e "${RED}✗ hostapd failed to start${NC}"
    journalctl -u hostapd --no-pager -n 10
fi

echo -e "${YELLOW}Step 8: Starting dnsmasq...${NC}"
systemctl start dnsmasq
sleep 2

if systemctl is-active --quiet dnsmasq; then
    echo -e "${GREEN}✓ dnsmasq started successfully${NC}"
else
    echo -e "${RED}✗ dnsmasq failed to start${NC}"
    journalctl -u dnsmasq --no-pager -n 10
fi

echo -e "${YELLOW}Step 9: Verifying configuration...${NC}"
echo "Interface status:"
ip addr show wlan0 | grep inet

echo -e "\nDHCP server listening:"
netstat -tulpn | grep :67 || echo "DHCP server not listening!"

echo -e "\nDNS server listening:"
netstat -tulpn | grep :53 || echo "DNS server not listening!"

echo -e "\nHostapd status:"
iwconfig wlan0 2>/dev/null | head -2

echo -e "${GREEN}=== Fix Complete ===${NC}"
echo -e "${YELLOW}Try connecting your phone now!${NC}"
echo -e "WiFi: ${GREEN}${AP_SSID}${NC}"
echo -e "Password: ${GREEN}(as configured)${NC}"
echo -e "Expected IP range: ${GREEN}192.168.4.10 - 192.168.4.50${NC}"