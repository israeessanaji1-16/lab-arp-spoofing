#!/usr/bin/env bash
# =====================================================================
#  labhost_mode.sh  (Personne 4) — a lancer sur lab-host, dans lab/
#  Bascule le resolveur entre les deux modes, SANS toucher aux fichiers
#  de la Personne 1 (overlay Docker Compose).
#
#    bash personne4/scripts/replay/labhost_mode.sh vulnerable
#    bash personne4/scripts/replay/labhost_mode.sh secure
#
#  IFACE : interface VMnet2 de lab-host (defaut ens37).
# =====================================================================
set -euo pipefail
MODE="${1:?usage: labhost_mode.sh {vulnerable|secure}}"
IFACE="${IFACE:-ens37}"
LAB="$(cd "$(dirname "$0")/../../.." && pwd)"     # -> lab/
cd "$LAB"

case "$MODE" in
  vulnerable)
    echo "[*] MODE VULNERABLE (config Personne 1, DNSSEC off, Do53 seul)"
    docker compose -f docker-compose.yml down || true
    make IFACE="$IFACE" up
    ;;
  secure)
    echo "[*] MODE SECURISE (DNSSEC + DoT + DoH)"
    bash personne4/scripts/10_build_secure_resolver.sh
    sudo ip link set "$IFACE" promisc on
    docker compose -f docker-compose.yml -f personne4/docker-compose.secure.yml up -d --build
    ;;
  *) echo "mode inconnu : $MODE (vulnerable|secure)"; exit 1 ;;
esac

echo "[*] Etat des conteneurs :"
docker compose ps
echo "[+] Mode '$MODE' actif. Verifier depuis la victime :"
echo "    bash personne4/scripts/replay/victim_check.sh do53   # (et dot / doh en mode securise)"
