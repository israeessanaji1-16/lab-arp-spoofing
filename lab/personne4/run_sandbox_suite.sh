#!/usr/bin/env bash
# =====================================================================
#  run_sandbox_suite.sh  (Personne 4)
#  Rejoue toute la demonstration reproductible (sans les 2 VM) :
#    certificat -> DNSSEC -> DoT/DoH -> latence -> graphiques.
#  Regenere results/ et captures/ a l'identique.
#
#  Prerequis (Ubuntu/Debian) :
#    sudo apt install bind9 bind9utils bind9-dnsutils knot-dnsutils tshark tcpdump
#    pip install dnspython 'httpx[http2]' h2 matplotlib
#  Usage : bash run_sandbox_suite.sh
# =====================================================================
set -euo pipefail
cd "$(dirname "$0")"

echo "########## 1. Certificat TLS + verifications ##########"
bash scripts/10_build_secure_resolver.sh

echo; echo "########## 2. Demonstration DNSSEC (avant/apres) ##########"
bash scripts/20_demo_dnssec.sh >/dev/null && echo "   -> results/dnssec_demo.txt"

echo; echo "########## 3. Demonstration DNS chiffre DoT/DoH ##########"
bash scripts/30_demo_dot_doh.sh >/dev/null && echo "   -> results/encrypted_dns_demo.txt + captures/*.pcap"

echo; echo "########## 4. Mesures de latence ##########"
source scripts/_setup_local_island.sh
island_build >/dev/null
python3 -I scripts/40_latency_bench.py --n 80 --warmup 15
island_stop >/dev/null 2>&1 || true
pkill -9 -x named 2>/dev/null || true

echo; echo "########## 5. Graphiques ##########"
python3 -I scripts/50_make_plots.py

echo; echo "[+] Suite terminee. Resultats dans results/ et captures/."
