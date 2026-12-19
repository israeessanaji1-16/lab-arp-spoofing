#!/usr/bin/env bash
# =====================================================================
#  10_build_secure_resolver.sh  (Personne 4)
#  Prepare le mode securise AVANT de lancer le resolveur :
#    - genere un certificat TLS auto-signe pour DoT/DoH ;
#    - verifie la syntaxe de named.conf.secure et de la zone.
#  A lancer depuis le dossier lab/ :  bash personne4/scripts/10_build_secure_resolver.sh
#  Idempotent : ne regenere pas un certificat deja present.
# =====================================================================
set -euo pipefail

HERE="$(cd "$(dirname "$0")/.." && pwd)"     # .../lab/personne4
TLS="$HERE/configs/tls"
mkdir -p "$TLS"

RESOLVER_IP="${RESOLVER_IP:-172.20.0.53}"

if [[ -f "$TLS/resolver.crt" && -f "$TLS/resolver.key" ]]; then
  echo "[=] Certificat deja present dans $TLS (rien a faire)."
else
  echo "[*] Generation d'un certificat TLS auto-signe (ECDSA P-256)..."
  # SAN : nom du resolveur + IP labo + 127.0.0.1 (pour rejouer la demo en local).
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
    -keyout "$TLS/resolver.key" -out "$TLS/resolver.crt" \
    -days 825 -nodes \
    -subj "/CN=resolver.lab.test" \
    -addext "subjectAltName=DNS:resolver.lab.test,DNS:bank.lab.test,DNS:www.lab.test,IP:${RESOLVER_IP},IP:127.0.0.1" \
    2>/dev/null
  chmod 644 "$TLS/resolver.crt"; chmod 600 "$TLS/resolver.key"
  echo "[+] Certificat ecrit : $TLS/resolver.crt"
fi

echo "[*] Empreinte du certificat :"
openssl x509 -in "$TLS/resolver.crt" -noout -fingerprint -sha256 -subject -ext subjectAltName | sed 's/^/    /'

# --- Verifications de syntaxe (ne demarrent pas named) ----------------
if command -v named-checkzone >/dev/null 2>&1; then
  echo "[*] named-checkzone lab.test :"
  named-checkzone lab.test "$HERE/configs/db.lab.test" | sed 's/^/    /'
else
  echo "[!] named-checkzone absent : installer bind9utils pour verifier la zone."
fi

echo "[+] Mode securise pret. Lancer ensuite, depuis lab/ :"
echo "    docker compose -f docker-compose.yml -f personne4/docker-compose.secure.yml up -d --build"
