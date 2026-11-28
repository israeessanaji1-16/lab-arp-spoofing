#!/usr/bin/env bash
set -u

echo "[*] Arret des outils d'attaque..."

for f in /tmp/arpspoof1.pid /tmp/arpspoof2.pid /tmp/dnsspoof.pid /tmp/fakeweb.pid /tmp/rogue-dnsmasq.pid; do
  if [ -f "$f" ]; then
    kill "$(cat "$f")" 2>/dev/null || true
    rm -f "$f"
  fi
done

pkill -f 'arpspoof' 2>/dev/null || true
pkill -f 'dnsspoof' 2>/dev/null || true
pkill -f 'http.server 80' 2>/dev/null || true
pkill -f 'rogue-dnsmasq.conf' 2>/dev/null || true

sysctl -w net.ipv4.ip_forward=0 >/dev/null

echo "[+] Outils arretes, ip_forward desactive."
echo "[+] Sur lab-host, relancer : make check"
