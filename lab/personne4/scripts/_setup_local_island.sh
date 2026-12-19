#!/usr/bin/env bash
# =====================================================================
#  _setup_local_island.sh  (Personne 4) — source-able
#  Monte, en local et SANS Docker ni root, une reproduction fidele du
#  mecanisme DNSSEC/DoT/DoH du labo, pour PROUVER le comportement
#  cryptographique sans avoir besoin des deux VM VMnet2.
#
#  "Ilot de confiance" (island of trust) lab.test, ancre = DNSKEY locale,
#  car la zone du labo est autoritative et non rattachee a la racine.
#
#  Trois instances named (BIND 9.18) sur 127.0.0.1, ports hauts :
#    auth  :5353        autoritative, zone lab.test SIGNEE (dnssec-policy)
#    val   :5300 / DoT :5853 / DoH :5443   resolveur recursif VALIDANT
#    rogue :5355        autoritative, zone lab.test FALSIFIEE, NON signee
#                       (bank/www -> 172.20.0.66, l'attaquant)
#    val_attacked :5360 resolveur validant qui interroge le rogue
#
#  Ports hauts = execution sans privileges. En production/labo les ports
#  standard sont 53 (Do53), 853 (DoT), 443 (DoH) : mecanisme identique.
# =====================================================================
set -euo pipefail

P4="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN="$P4/.run"
TLS="$P4/configs/tls"
ZONE_SRC="$P4/configs/db.lab.test"

AUTH_PORT=5353
VAL_PORT=5300 ; VAL_DOT=5853 ; VAL_DOH=5443
PLAIN_PORT=5301          # resolveur Do53 recursif SANS validation (reference "classique")
ROGUE_PORT=5355
VALATK_PORT=5360

island_stop() {
  # Bac a sable : aucun autre named legitime -> on arrete toutes les instances.
  pkill -9 -x named 2>/dev/null || true
  sleep 1
}

island_build() {
  island_stop
  # Nettoyage des artefacts inline-signing eventuellement ecrits a cote de la source
  rm -f "$P4/configs/db.lab.test.signed" "$P4/configs/db.lab.test.signed.jnl"
  rm -rf "$RUN"; mkdir -p "$RUN"/{auth/keys,val,rogue,valatk,plain}
  # Copie jetable de la zone : tous les artefacts de signature restent dans .run
  cp "$ZONE_SRC" "$RUN/auth/db.lab.test"

  # --- instance AUTH : zone signee ---------------------------------
  cat > "$RUN/auth/named.conf" <<EOF
options {
  directory "$RUN/auth";
  key-directory "$RUN/auth/keys";
  pid-file "$RUN/auth/named.pid";
  listen-on port $AUTH_PORT { 127.0.0.1; };
  listen-on-v6 { none; };
  recursion no;
  dnssec-validation no;
};
controls { };
zone "lab.test" {
  type master;
  file "$RUN/auth/db.lab.test";
  dnssec-policy default;
  inline-signing yes;
};
EOF

  # --- instance ROGUE : zone falsifiee, NON signee -----------------
  cat > "$RUN/rogue/db.lab.test" <<EOF
\$TTL 60
@   IN  SOA ns.lab.test. admin.lab.test. ( 2026121999 3600 600 1209600 60 )
@   IN  NS  ns.lab.test.
ns      IN  A   172.20.0.53
bank    IN  A   172.20.0.66
www     IN  A   172.20.0.66
EOF
  cat > "$RUN/rogue/named.conf" <<EOF
options {
  directory "$RUN/rogue";
  pid-file "$RUN/rogue/named.pid";
  listen-on port $ROGUE_PORT { 127.0.0.1; };
  listen-on-v6 { none; };
  recursion no;
  dnssec-validation no;
};
controls { };
zone "lab.test" { type master; file "$RUN/rogue/db.lab.test"; };
EOF

  named -c "$RUN/auth/named.conf"
  named -c "$RUN/rogue/named.conf"

  # Laisser le temps a l'inline-signing de produire DNSKEY + RRSIG sur bank
  for i in $(seq 1 40); do
    if dig +dnssec +noall +answer @127.0.0.1 -p $AUTH_PORT bank.lab.test A | grep -q RRSIG ; then break; fi
    sleep 0.5
  done

  # --- Extraction de l'ancre de confiance (DNSKEY de lab.test) -----
  # On prend la cle KSK/CSK (flags 257) : flags proto alg "cle-base64".
  local anchor
  anchor="$(dig +noall +answer @127.0.0.1 -p $AUTH_PORT lab.test DNSKEY \
    | awk '$4=="DNSKEY" && $5=="257"{flags=$5;proto=$6;alg=$7;key="";for(i=8;i<=NF;i++)key=key $i; print flags" "proto" "alg" \""key"\""; exit}')"
  echo "$anchor" > "$RUN/anchor.txt"

  local TA_BLOCK="trust-anchors { \"lab.test.\" static-key $anchor; };"

  # --- instance VAL : resolveur recursif validant -> auth ----------
  cat > "$RUN/val/named.conf" <<EOF
tls lab-tls { key-file "$TLS/resolver.key"; cert-file "$TLS/resolver.crt"; };
http lab-http { endpoints { "/dns-query"; }; };
options {
  directory "$RUN/val";
  pid-file "$RUN/val/named.pid";
  listen-on port $VAL_PORT { 127.0.0.1; };
  listen-on port $VAL_DOT tls lab-tls { 127.0.0.1; };
  listen-on port $VAL_DOH tls lab-tls http lab-http { 127.0.0.1; };
  listen-on-v6 { none; };
  recursion yes;
  allow-recursion { 127.0.0.1; };
  dnssec-validation yes;
};
controls { };
$TA_BLOCK
zone "lab.test" { type forward; forward only; forwarders { 127.0.0.1 port $AUTH_PORT; }; };
EOF

  # --- instance VAL_ATTACKED : meme ancre, interroge le ROGUE ------
  cat > "$RUN/valatk/named.conf" <<EOF
options {
  directory "$RUN/valatk";
  pid-file "$RUN/valatk/named.pid";
  listen-on port $VALATK_PORT { 127.0.0.1; };
  listen-on-v6 { none; };
  recursion yes;
  allow-recursion { 127.0.0.1; };
  dnssec-validation yes;
};
controls { };
$TA_BLOCK
zone "lab.test" { type forward; forward only; forwarders { 127.0.0.1 port $ROGUE_PORT; }; };
EOF

  # --- instance PLAIN : recursif Do53 SANS validation --------------
  cat > "$RUN/plain/named.conf" <<EOF
options {
  directory "$RUN/plain";
  pid-file "$RUN/plain/named.pid";
  listen-on port $PLAIN_PORT { 127.0.0.1; };
  listen-on-v6 { none; };
  recursion yes;
  allow-recursion { 127.0.0.1; };
  dnssec-validation no;
};
controls { };
zone "lab.test" { type forward; forward only; forwarders { 127.0.0.1 port $AUTH_PORT; }; };
EOF

  named -c "$RUN/val/named.conf"
  named -c "$RUN/valatk/named.conf"
  named -c "$RUN/plain/named.conf"
  sleep 2
  echo "[+] Ilot de confiance pret. Ancre : $(cat "$RUN/anchor.txt" | cut -c1-40)..."
}

export P4 RUN TLS AUTH_PORT VAL_PORT VAL_DOT VAL_DOH PLAIN_PORT ROGUE_PORT VALATK_PORT
