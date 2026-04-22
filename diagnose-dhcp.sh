#!/bin/bash

echo "=== DHCP Diagnosis ==="
echo "1. Interface Status:"
ip addr show wlan0

echo -e "\n2. dnsmasq Status:"
systemctl status dnsmasq --no-pager

echo -e "\n3. dnsmasq Process:"
ps aux | grep dnsmasq

echo -e "\n4. DHCP Range Check:"
cat /etc/dnsmasq.conf | grep -E "dhcp-range|interface"

echo -e "\n5. Port Check:"
netstat -tulpn | grep :53
netstat -tulpn | grep :67

echo -e "\n6. dnsmasq Logs:"
journalctl -u dnsmasq --no-pager -n 20

echo -e "\n7. Interface Route:"
ip route show dev wlan0