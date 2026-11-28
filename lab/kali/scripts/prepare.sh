#!/usr/bin/env bash
set -euo pipefail

IFACE="${IFACE:-eth1}"
KALI_IP="172.20.0.66"

echo "[*] Installation des outils d'attaque et de capture..."
apt-get update
apt-get install -y dsniff ettercap-text-only bettercap wireshark tcpdump dnsmasq python3

echo "[*] Activation du relais IP (MITM transparent)"
sysctl -w net.ipv4.ip_forward=1

echo "[*] Configuration de $IFACE en $KALI_IP/24"
if ! ip addr show dev "$IFACE" | grep -q "$KALI_IP"; then
    ip link set "$IFACE" up
    ip addr add "$KALI_IP/24" dev "$IFACE"
fi
ip -br addr show "$IFACE"

mkdir -p "$(dirname "$0")/../captures"
echo "[+] Kali pret. Verifier avec : ping -c2 172.20.0.10"
