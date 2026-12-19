#!/usr/bin/env bash
# =====================================================================
#  30_demo_dot_doh.sh  (Personne 4)
#  Demontre que le transport DNS chiffre (DoT/DoH) cache la requete,
#  contrairement au DNS classique (Do53) visible en clair.
#
#  Produit, pour analyse Wireshark par le jury :
#    captures/dns_do53_cleartext.pcap   (requete lisible)
#    captures/dns_dot_encrypted.pcap    (TLS, requete cachee)
#    captures/dns_doh_encrypted.pcap    (HTTPS/TLS, requete cachee)
#    results/encrypted_dns_demo.txt     (transcription)
#
#  Usage :  bash scripts/30_demo_dot_doh.sh   (necessite sudo pour tcpdump)
# =====================================================================
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/_setup_local_island.sh

OUT="results/encrypted_dns_demo.txt"; mkdir -p results captures
CA="configs/tls/resolver.crt"; HOST="resolver.lab.test"
exec > >(tee "$OUT") 2>&1

echo "===================================================================="
echo " DEMONSTRATION DNS CHIFFRE (DoT / DoH) — Personne 4"
echo " Date : $(date -u +%Y-%m-%dT%H:%M:%SZ) (UTC)  |  $(kdig -V 2>/dev/null)"
echo "===================================================================="
echo "[*] Montage du resolveur (Do53 :$VAL_PORT, DoT :$VAL_DOT, DoH :$VAL_DOH)..."
island_build >/dev/null

# --- fonction : capture pendant une requete -------------------------
capture_query() {
  local name="$1" port="$2" pcap="captures/$3"; shift 3
  sudo tcpdump -i lo -nn -w "$pcap" "port $port" >/dev/null 2>&1 &
  local tpid=$!; sleep 1
  "$@" >/dev/null 2>&1 || true
  sleep 1; sudo kill "$tpid" 2>/dev/null || true; wait "$tpid" 2>/dev/null || true
  echo "    [capture] $pcap"
}

echo; echo "[*] Capture des trois transports pour la meme requete bank.lab.test A ..."
capture_query "Do53" "$VAL_PORT" "dns_do53_cleartext.pcap" \
  kdig @127.0.0.1 -p "$VAL_PORT" bank.lab.test A
capture_query "DoT"  "$VAL_DOT"  "dns_dot_encrypted.pcap" \
  kdig +tls +tls-ca="$CA" +tls-hostname="$HOST" @127.0.0.1 -p "$VAL_DOT" bank.lab.test A
capture_query "DoH"  "$VAL_DOH"  "dns_doh_encrypted.pcap" \
  kdig +https +tls-ca="$CA" +tls-hostname="$HOST" @127.0.0.1 -p "$VAL_DOH" bank.lab.test A

echo; echo "####################################################################"
echo "# A. DNS CLASSIQUE (Do53) — la requete et la reponse sont EN CLAIR"
echo "####################################################################"
echo "--- Decodage protocole (tshark) ---"
tshark -r captures/dns_do53_cleartext.pcap -Y dns -T fields \
  -e frame.number -e _ws.col.Protocol -e dns.qry.name -e dns.a 2>/dev/null | sed 's/^/    /'
echo "--- Question DNS lisible dans la capture ? (tshark dns.qry.name) ---"
q=$(tshark -r captures/dns_do53_cleartext.pcap -T fields -e dns.qry.name 2>/dev/null | grep -c . || true)
c=$(strings captures/dns_do53_cleartext.pcap | grep -ci bank || true)
echo "    questions DNS en clair : $q   |   label 'bank' dans les octets : $c"
echo "    => requete ET reponse EN CLAIR (interceptables et modifiables)"

echo; echo "####################################################################"
echo "# B. DNS over TLS (DoT, port 853) — transport CHIFFRE"
echo "####################################################################"
echo "--- Protocoles vus par Wireshark (aucune couche DNS en clair) ---"
tshark -r captures/dns_dot_encrypted.pcap -T fields -e _ws.col.Protocol 2>/dev/null \
  | sort | uniq -c | sed 's/^/    /'
echo "--- Couche DNS en clair ? (tshark -Y dns) ---"
n=$(tshark -r captures/dns_dot_encrypted.pcap -Y dns 2>/dev/null | wc -l)
echo "    trames DNS en clair : $n"
c=$(strings captures/dns_dot_encrypted.pcap | grep -ci bank || true)
echo "    label 'bank' dans les octets : $c  -> requete CHIFFREE (invisible)"

echo; echo "####################################################################"
echo "# C. DNS over HTTPS (DoH, port 443) — transport CHIFFRE"
echo "####################################################################"
tshark -r captures/dns_doh_encrypted.pcap -T fields -e _ws.col.Protocol 2>/dev/null \
  | sort | uniq -c | sed 's/^/    /'
n=$(tshark -r captures/dns_doh_encrypted.pcap -Y dns 2>/dev/null | wc -l)
echo "    trames DNS en clair : $n"
c=$(strings captures/dns_doh_encrypted.pcap | grep -ci bank || true)
echo "    label 'bank' dans les octets : $c  -> requete CHIFFREE (invisible)"

echo; echo "####################################################################"
echo "# CONCLUSION"
echo "####################################################################"
cat <<'TXT'
  - Do53 : le nom demande (bank.lab.test) et la reponse circulent en clair.
    Un attaquant en MITM (ARP spoofing) peut les lire ET les reecrire
    (c'est exactement l'injection dnsspoof de la Personne 2).
  - DoT/DoH : seul du trafic TLS est visible ; le nom demande n'apparait
    plus en clair. Une reponse injectee en UDP/53 par dnsspoof ne
    correspond a aucune session TLS etablie : elle est ignoree.
  - Limite : DoT/DoH protegent le CANAL client<->resolveur, pas la couche 2.
    L'attaquant peut toujours couper la connexion (deni de service), et le
    nom de serveur (SNI resolver.lab.test) peut rester visible sans ECH.
TXT

island_stop >/dev/null 2>&1 || true
echo; echo "[+] Transcription : $OUT  |  pcaps dans captures/"
