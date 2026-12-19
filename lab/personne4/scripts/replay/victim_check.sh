#!/usr/bin/env bash
# =====================================================================
#  victim_check.sh  (Personne 4) — a lancer sur lab-host
#  Interroge bank.lab.test DEPUIS la victime, via le transport choisi,
#  et affiche l'adresse obtenue (preuve avant/apres).
#    do53 : DNS classique     (attendu sous attaque : 172.20.0.66 = faux site)
#    dot  : DNS over TLS       (attendu sous attaque : 172.20.0.50 = vrai site)
#    doh  : DNS over HTTPS     (attendu sous attaque : 172.20.0.50 = vrai site)
#  La victime (ubuntu 22.04 + dnsutils) dispose de dig 9.18 : +tls / +https OK.
#  Usage : bash personne4/scripts/replay/victim_check.sh {do53|dot|doh}
# =====================================================================
set -euo pipefail
T="${1:-do53}"; R="172.20.0.53"
echo "[*] bank.lab.test via $T (resolveur $R) :"
case "$T" in
  do53) docker exec victim dig +short @"$R" bank.lab.test A ;;
  dot)  docker exec victim dig +short +tls   @"$R" bank.lab.test A ;;
  doh)  docker exec victim dig +short +https @"$R" bank.lab.test A ;;
  *) echo "transport inconnu : $T (do53|dot|doh)"; exit 1 ;;
esac
echo "[i] 172.20.0.50 = vrai site (realweb) ; 172.20.0.66 = faux site (Kali)."
