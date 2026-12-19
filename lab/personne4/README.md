# Personne 4 — Contre-mesures et mesures chiffrées

> Objectif 4 du sujet : *Showcase countermeasures such as DNSSEC and encrypted DNS queries.*
> Prolonge, **sans les modifier**, les parties des Personnes 1 (infra), 2 (attaques) et 3 (détection).
> Déposer ce dossier dans `lab/personne4/` du dépôt commun.

## 1. Ce que contient cette partie

| Dossier | Contenu |
|---|---|
| `configs/` | `named.conf.secure` (DNSSEC + DoT + DoH), zone, certificat TLS (`tls/`) |
| `docker-compose.secure.yml` | Overlay « mode sécurisé » (n'écrase pas la config Personne 1) |
| `scripts/` | Démos exécutables : DNSSEC (`20`), DNS chiffré (`30`), latence (`40`), graphiques (`50`) |
| `scripts/replay/` | Rejeu des attaques sur le labo réel (lab-host + Kali) |
| `captures/` | Captures `.pcap` (clair vs chiffré) |
| `results/` | Transcriptions, CSV/JSON de latence, graphiques, tableau Attaque×Protection |
| `report/` | `rapport_personne4.md` (+ PDF) |

## 2. Prérequis et versions

- **Labo** : BIND9 **9.18** (image `internetsystemsconsortium/bind9:9.18`), Docker Compose, VMnet2.
- **Démos reproductibles** (toute machine Linux, sans les 2 VM) :
  ```bash
  sudo apt install bind9 bind9utils bind9-dnsutils knot-dnsutils tshark tcpdump
  pip install dnspython 'httpx[http2]' h2 matplotlib
  ```
  Testé avec BIND 9.18.39, knot-dnsutils 3.3.4, tshark 4.2.2, dnspython 2.9.2.

## 3. Deux modes du laboratoire

```bash
# Sur lab-host, dans lab/ :
bash personne4/scripts/replay/labhost_mode.sh vulnerable   # attaques rejouables (config P1)
bash personne4/scripts/replay/labhost_mode.sh secure       # DNSSEC + DoT + DoH
```
Le mode sécurisé empile `docker-compose.secure.yml` par-dessus la configuration
d'origine : aucun fichier des autres personnes n'est modifié. Retour à l'état initial :
relancer le mode `vulnerable` (ou `docker compose ... down`).

## 4. Rejouer la démonstration complète (sans les 2 VM)

```bash
cd personne4
bash run_sandbox_suite.sh
```
Regénère `results/` et `captures/` à l'identique :
DNSSEC avant/après → DNS chiffré clair/chiffré → latence → graphiques.

## 5. Exécuter chaque test séparément

```bash
bash scripts/10_build_secure_resolver.sh    # certificat TLS + vérif. syntaxe (named-checkconf/checkzone)
bash scripts/20_demo_dnssec.sh              # -> results/dnssec_demo.txt
bash scripts/30_demo_dot_doh.sh             # -> results/encrypted_dns_demo.txt + captures/*.pcap (sudo requis)

# Latence (nécessite l'îlot démarré) :
source scripts/_setup_local_island.sh && island_build
python3 scripts/40_latency_bench.py --n 80 --warmup 15   # -> results/latency_raw.csv + latency_stats.json
island_stop
python3 scripts/50_make_plots.py            # -> results/latency_*.png
```

## 6. Captures Wireshark

- `captures/dns_do53_cleartext.pcap` — requête/réponse DNS **lisibles** (filtre `dns`).
- `captures/dns_dot_encrypted.pcap` — uniquement `TLSv1.3` (filtre `tls`), aucune couche DNS.
- `captures/dns_doh_encrypted.pcap` — uniquement `TLSv1.3`/HTTP2, aucune couche DNS.
- Sur le labo réel : `dns_vulnerable.pcap` / `dns_secure.pcap` (voir `scripts/replay/README.md`).

## 7. Rejeu des attaques avant/après (labo réel)

Voir `scripts/replay/README.md`. En résumé, sous attaque `dnsspoof` de la Personne 2 :
`victim_check.sh do53` → `172.20.0.66` (faux site) ; `victim_check.sh dot|doh` →
`172.20.0.50` (vrai site). Les scripts de la Personne 2 sont réutilisés tels quels.

## 8. Résultats clés

- **DNSSEC** : réponse falsifiée → `SERVFAIL` (rejetée) ; cas légitime → drapeau `ad` + `fully validated`.
- **DoT/DoH** : 0 trame DNS en clair ; la requête `bank.lab.test` n'est plus interceptable.
- **Latence** : DNSSEC +71 %, DoT +800 %, DoH +17 800 % (biais de méthode expliqué §4.10/4.12 du rapport).
- **Tableau Attaque×Protection** : `results/attack_protection_matrix.md`.

## 9. Dépannage

| Symptôme | Cause / solution |
|---|---|
| `named-checkconf` refuse DoT/DoH | BIND < 9.18 : mettre à jour (DoT/DoH natifs depuis 9.18). |
| `dnssec-policy ... requires ... inline-signing` | Ajouter `inline-signing yes;` à la zone (obligatoire en 9.18). |
| DoH échoue côté Python | Installer le support HTTP/2 : `pip install 'httpx[http2]' h2`. |
| Démo DNSSEC : clés multiples / SERVFAIL au cas légitime | Anciennes instances `named` résiduelles : `pkill -9 -x named` puis relancer (les scripts le font). |
| `tcpdump: permission denied` | Les captures nécessitent `sudo` (scripts `30`). |
| Victime : `dig +tls` inconnu | Image victime < 9.18 ; `dig` 9.18 gère `+tls`/`+https`. |
| lab-host ne pingue pas ses conteneurs macvlan | Normal (cf. README Personne 1) ; tester depuis Kali ou `docker exec`. |

## 10. Périmètre éthique

Toutes les manipulations restent **strictement confinées** au réseau isolé VMnet2 du
laboratoire universitaire, contre les machines du groupe. Aucune utilisation sur un
autre réseau.
