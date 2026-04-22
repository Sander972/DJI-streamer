# Interface configuration
interface=${AP_INTERFACE}
bind-interfaces

# DHCP configuration
dhcp-range=${DHCP_RANGE},255.255.255.0,24h
dhcp-option=3,${AP_IP}
dhcp-option=6,${AP_IP}

# DNS configuration - redirect all domains to our IP (captive portal)
address=/#/${AP_IP}

# Don't read /etc/hosts
no-hosts

# Don't read /etc/resolv.conf
no-resolv

# Cache size
cache-size=1000
