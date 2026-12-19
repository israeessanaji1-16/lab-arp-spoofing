# Bilan — Personne 4 (Contre-mesures)

## Ce qui a été implémenté et TESTÉ (preuves jointes)

| Élément | Preuve | État |
|---|---|---|
| DNSSEC : zone signée (dnssec-policy, ECDSAP256SHA256) | `results/dnssec_demo.txt` (DNSKEY + RRSIG) | ✅ exécuté |
| DNSSEC : résolution légitime validée (flag `ad`, `fully validated`) | `results/dnssec_demo.txt` | ✅ exécuté |
| DNSSEC : réponse falsifiée rejetée (`SERVFAIL`, `broken trust chain`) | `results/dnssec_demo.txt` | ✅ exécuté |
| DoT (port 853) natif BIND 9.18 | `captures/dns_dot_encrypted.pcap` | ✅ exécuté |
| DoH (port 443, /dns-query) natif BIND 9.18 | `captures/dns_doh_encrypted.pcap` | ✅ exécuté |
| Preuve clair vs chiffré (tshark) | `results/encrypted_dns_demo.txt` | ✅ exécuté |
| Latence Do53/DNSSEC/DoT/DoH (100 mesures/config, stats, P95) | `results/latency_raw.csv`, `latency_stats.json` | ✅ exécuté |
| Graphiques (latence + surcoût) | `results/latency_comparison.png`, `latency_overhead.png` | ✅ exécuté |
| Tableau Attaque × Protection | `results/attack_protection_matrix.md` | ✅ rédigé |
| Config labo sécurisée (syntaxe validée) | `named-checkconf configs/named.conf.secure` OK | ✅ vérifié |
| Rapport Chapitre 4 (+ PDF) | `report/rapport_personne4.md` / `.pdf` | ✅ rédigé |

## Ce qui N'A PAS été exécuté ici (nécessite les 2 VM du labo)

- **Rejeu des attaques `arpspoof`/`dnsspoof` avec captures avant/après** sur le segment
  L2 VMnet2 : impossible dans un bac à sable cloud (pas de macvlan ni de 2ᵉ VM).
  → Scripts prêts fournis (`scripts/replay/`) ; captures `dns_vulnerable.pcap` /
  `dns_secure.pcap` à produire sur le labo. **Aucune capture d'attaque n'a été simulée.**
- **DNSSEC bloquant l'attaque côté victime** : le *mécanisme* est prouvé ici (SERVFAIL) ;
  le *rejeu sur le labo* suppose une victime validante (procédure dans `scripts/replay/README.md`).

## Limites connues (détaillées §4.13 du rapport)

- Îlot de confiance (zone locale, ancre statique) ; pas de chaîne vers la racine.
- Latence mesurée sur loopback : ordre de grandeur et ordonnancement fiables, surcoût %
  variable (base Do53 sous la ms) ; DoH majoré par l'instanciation d'un client HTTP/2 par requête.

## Démonstration devant le jury (commandes)

```bash
# 0. Tout rejouer sans les 2 VM (preuves DNSSEC + DNS chiffré + latence + graphes) :
cd personne4 && bash run_sandbox_suite.sh

# 1. DNSSEC avant/apres :      cat results/dnssec_demo.txt
# 2. Clair vs chiffre :        wireshark captures/dns_do53_cleartext.pcap  (filtre dns)
#                              wireshark captures/dns_dot_encrypted.pcap   (filtre tls)
# 3. Latence :                 results/latency_comparison.png + latency_overhead.png
# 4. Tableau :                 results/attack_protection_matrix.md
# 5. Rapport :                 report/rapport_personne4.pdf

# Sur le labo reel (2 VM), avant/apres attaque :
bash personne4/scripts/replay/labhost_mode.sh vulnerable   # puis kali_replay_dns.sh vulnerable
bash personne4/scripts/replay/victim_check.sh do53         # -> 172.20.0.66 (faux site)
bash personne4/scripts/replay/labhost_mode.sh secure       # puis kali_replay_dns.sh secure
bash personne4/scripts/replay/victim_check.sh dot          # -> 172.20.0.50 (vrai site)
```

## Intégration (ne casse rien)

Tout vit dans `personne4/`. Le mode sécurisé est un **overlay** Docker Compose ; la
configuration de la Personne 1 et les scripts de la Personne 2 sont réutilisés tels
quels. Rien des Personnes 1, 2, 3 n'est supprimé ou modifié.

> ⚠️ Aucun push GitHub n'a été effectué. Pour intégrer : copier `personne4/` dans `lab/`,
> puis `git switch -c contremesures-personne4 && git add lab/personne4 && git commit`.
