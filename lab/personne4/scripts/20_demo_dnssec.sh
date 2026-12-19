#!/usr/bin/env bash
# =====================================================================
#  20_demo_dnssec.sh  (Personne 4)
#  Demonstration DNSSEC AVANT / APRES, entierement executee et verifiable.
#  Produit : results/dnssec_demo.txt (transcription horodatee).
#
#  Scenario : la Personne 2 fait croire que bank.lab.test = 172.20.0.66.
#    AVANT  : un resolveur sans validation ACCEPTE le faux enregistrement.
#    APRES  : un resolveur validant (ancre lab.test) REJETTE le faux (SERVFAIL),
#             et delv montre la chaine de confiance rompue.
#
#  Usage :  bash scripts/20_demo_dnssec.sh
# =====================================================================
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/_setup_local_island.sh

OUT="results/dnssec_demo.txt"
mkdir -p results
exec > >(tee "$OUT") 2>&1

echo "===================================================================="
echo " DEMONSTRATION DNSSEC — Personne 4"
echo " Date        : $(date -u +%Y-%m-%dT%H:%M:%SZ) (UTC)"
echo " BIND        : $(named -v)"
echo " Methode     : ilot de confiance lab.test, ancre = DNSKEY locale"
echo "===================================================================="

echo; echo "[*] Montage de l'ilot de confiance (auth signe / val validant / rogue falsifie)..."
island_build >/dev/null
echo "    Ancre de confiance (DNSKEY KSK lab.test) :"
echo "      $(cat .run/anchor.txt)"
# Fichier d'ancre pour delv
{ echo "trusted-keys {"; echo "    \"lab.test.\" $(cat .run/anchor.txt);"; echo "};"; } > .run/anchor_delv.key

echo; echo "####################################################################"
echo "# PREUVE 1 — La zone lab.test est signee (DNSKEY + RRSIG)"
echo "####################################################################"
echo "--- DNSKEY lab.test (algo 13 = ECDSAP256SHA256) ---"
dig +multiline +noall +answer @127.0.0.1 -p "$AUTH_PORT" lab.test DNSKEY
echo "--- bank.lab.test A + sa signature RRSIG ---"
dig +dnssec +noall +answer @127.0.0.1 -p "$AUTH_PORT" bank.lab.test A

echo; echo "####################################################################"
echo "# PREUVE 2 — Resolution LEGITIME validee cryptographiquement"
echo "####################################################################"
echo "--- Resolveur validant val (port $VAL_PORT) : on attend le flag 'ad' et 172.20.0.50 ---"
dig @127.0.0.1 -p "$VAL_PORT" bank.lab.test A +dnssec | grep -E -- '->>HEADER|flags:|^bank\.lab\.test'
echo
echo "--- delv (validateur de reference) contre l'autoritatif signe ---"
delv @127.0.0.1 -p "$AUTH_PORT" -a .run/anchor_delv.key +root=lab.test bank.lab.test A 2>&1 \
  | grep -v "is deprecated"

echo; echo "####################################################################"
echo "# PREUVE 3 — Reponse FALSIFIEE : acceptee AVANT, rejetee APRES"
echo "####################################################################"
echo "--- AVANT : victime vulnerable (resolveur rogue, aucune validation) ---"
FAUX=$(dig +short @127.0.0.1 -p "$ROGUE_PORT" bank.lab.test A)
echo "    bank.lab.test -> $FAUX   (172.20.0.66 = Kali : le faux site est ACCEPTE)"
echo
echo "--- APRES : resolveur validant interrogeant la meme source falsifiee ---"
echo "    (port $VALATK_PORT, meme ancre lab.test) : on attend SERVFAIL"
dig @127.0.0.1 -p "$VALATK_PORT" bank.lab.test A +dnssec | grep -E -- '->>HEADER|flags:'
echo
echo "--- delv contre la source falsifiee : chaine de confiance rompue ---"
delv @127.0.0.1 -p "$ROGUE_PORT" -a .run/anchor_delv.key +root=lab.test bank.lab.test A 2>&1 \
  | grep -v "is deprecated"

echo; echo "####################################################################"
echo "# CONCLUSION"
echo "####################################################################"
cat <<'TXT'
  - Sans DNSSEC, l'injection DNS de la Personne 2 reussit : la victime
    accepte bank.lab.test = 172.20.0.66 et chargerait le faux site.
  - Avec validation DNSSEC (ancre lab.test), la reponse falsifiee n'a pas
    de signature valide : le resolveur renvoie SERVFAIL. La victime
    n'obtient AUCUNE adresse plutot qu'une fausse adresse.
  - Limite experimentale : lab.test est une zone locale autoritative sans
    chaine vers la racine ; la confiance repose sur une ancre statique
    distribuee (ilot de confiance). En production, la chaine DS/DNSKEY
    remonte jusqu'a la racine signee.
TXT

island_stop >/dev/null 2>&1 || true
echo; echo "[+] Transcription enregistree dans $OUT"
