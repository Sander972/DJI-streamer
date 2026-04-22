#!/bin/bash

echo "Restoring WiFi Client Mode..."

# Stop AP services
systemctl stop hostapd dnsmasq

# Restore wpa_supplicant
systemctl unmask wpa_supplicant
systemctl enable wpa_supplicant

# Find and restore the most recent backup
BACKUP=$(ls -t /etc/wpa_supplicant/wpa_supplicant.conf.backup* 2>/dev/null | head -1)

if [ -n "$BACKUP" ]; then
    echo "Restoring backup: $BACKUP"
    cp "$BACKUP" /etc/wpa_supplicant/wpa_supplicant.conf
else
    echo "No backup found - you'll need to configure WiFi manually"
fi

# Reset interface
ip link set wlan0 down
ip addr flush dev wlan0
ip link set wlan0 up

# Clean dhcpcd config (remove AP static IP)
sed -i '/# Static IP configuration for Access Point/,$d' /etc/dhcpcd.conf
sed -i '/interface wlan0/,$d' /etc/dhcpcd.conf

# Restart services
systemctl restart dhcpcd
systemctl restart wpa_supplicant

echo "Done! WiFi client mode restored."
echo "Wait 30 seconds, then check: iwconfig wlan0"