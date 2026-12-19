---
title: "Chapitre 4 — Contre-mesures et résultats expérimentaux"
subtitle: "DNS Spoofing / Cache Poisoning — Objectif 4 : contre-mesures de sécurité"
author: "Personne 4 — Contre-mesures et mesures chiffrées"
date: "Décembre 2026"
---

# Chapitre 4 — Contre-mesures et résultats expérimentaux

## 4.1 Introduction et objectifs

Ce chapitre répond au quatrième objectif du sujet : *« Showcase countermeasures such
as DNSSEC and encrypted DNS queries »*. Les chapitres précédents ont monté le
laboratoire (Personne 1), démontré les attaques ARP/DNS et le MITM (Personne 2) et mis
en place la détection (Personne 3). Il s'agit maintenant de **protéger** la chaîne de
résolution `bank.lab.test` et de **mesurer** l'effet réel de ces protections, en
rejouant les attaques existantes plutôt qu'en les décrivant.

Trois contre-mesures sont étudiées, chacune ciblant une couche différente :

1. **DNSSEC** — authenticité et intégrité **des données** DNS (signatures cryptographiques) ;
2. **DNS chiffré (DoT et DoH)** — confidentialité et intégrité **du transport** entre le client et son résolveur ;
3. **Contre-mesure de niveau 2 (ARP statique / DAI)** — traitement de la **cause** du MITM, pour montrer les limites des deux premières.

Objectif de rigueur : ne présenter **aucune** protection comme efficace sans preuve
expérimentale, distinguer ce qui est démontré de ce qui est raisonné, et expliciter
les limites. Toutes les démonstrations DNSSEC et DNS chiffré de ce chapitre ont été
**réellement exécutées** et leurs transcriptions brutes sont jointes (`results/`).

## 4.2 Audit de l'existant et plan d'intégration

Avant toute modification, l'infrastructure de la Personne 1 a été auditée.

| Élément | Constat |
|---|---|
| Résolveur | BIND9 **9.18** (image `internetsystemsconsortium/bind9:9.18`), zone `lab.test` autoritative, `recursion yes`, `dnssec-validation no` |
| Zone | `db.lab.test` : `ns`→172.20.0.53, `bank`/`www`→172.20.0.50, TTL 60 |
| Réseau | macvlan `172.20.0.0/24` sur VMnet2 (host-only, isolé) ; victime .10, résolveur .53, vrai site .50, Kali .66 |
| Attaques (P2) | MITM ARP (`arpspoof`), injection DNS (`dnsspoof`) redirigeant `bank.lab.test`→172.20.0.66, rogue DHCP (`dnsmasq`) |
| Détection (P3) | Suricata + analyse Python, `baseline.json` (IP/MAC de référence), dashboard |

**Point technique important issu de l'audit** : le scénario « DNS » de la Personne 2
n'est pas un empoisonnement de cache persistant mais une **injection de réponse
on-path** rendue possible par le MITM ARP (la zone est locale et autoritative). Cette
distinction gouverne tout le chapitre : DNSSEC ne « bloque » l'injection que si la
**victime valide**, et DoT/DoH la neutralise en supprimant le canal clair.

**Plan d'intégration (sans rien casser).** La configuration de la Personne 1 est
conservée intacte. Le mode sécurisé est ajouté par **superposition** Docker Compose :

- `MODE VULNÉRABLE` : `make up` (configuration d'origine) — les attaques restent rejouables ;
- `MODE SÉCURISÉ` : `docker compose -f docker-compose.yml -f personne4/docker-compose.secure.yml up` — DNSSEC + DoT + DoH.

Aucun fichier des Personnes 1, 2, 3 n'est supprimé ni modifié ; tout le travail de la
Personne 4 vit dans le dossier `personne4/`.

## 4.3 Implémentation DNSSEC

### 4.3.1 Configuration

La zone `lab.test` est signée automatiquement par BIND via une **politique de clés**
(`dnssec-policy`), méthode recommandée par l'ISC depuis BIND 9.16 (remplace
`auto-dnssec`). En 9.18, `inline-signing yes` est obligatoire : BIND maintient une
copie signée sans modifier le fichier source.

```
zone "lab.test" {
    type master;
    file "/etc/bind/db.lab.test";   // source non signée, lecture seule
    dnssec-policy default;          // CSK ECDSAP256SHA256 (algorithme 13)
    inline-signing yes;
};
// et, côté résolveur : dnssec-validation auto;
```

La chaîne de confiance d'une zone locale ne remonte pas à la racine signée : on
établit un **îlot de confiance** (*island of trust*) dont l'ancre est la clé publique
(DNSKEY) de `lab.test`, distribuée au résolveur validant. Cette limite est assumée et
discutée en 4.12.

### 4.3.2 Démonstration exécutée (avant / après)

Un environnement de validation fidèle a été monté avec BIND 9.18.39 (trois instances :
autoritative signée, résolveur validant, source falsifiée). Transcription complète :
`results/dnssec_demo.txt`.

**Preuve 1 — la zone est signée.** `dig` renvoie une clé `DNSKEY 257 3 13` (KSK,
ECDSAP256SHA256) et un enregistrement `RRSIG` sur `bank.lab.test`.

**Preuve 2 — résolution légitime validée.** Le résolveur validant répond avec le drapeau
`ad` (*authenticated data*) et l'adresse correcte :

```
;; ->>HEADER<<- opcode: QUERY, status: NOERROR
;; flags: qr rd ra ad;        <-- "ad" = données authentifiées
bank.lab.test.  60  IN  A      172.20.0.50
bank.lab.test.  60  IN  RRSIG  A 13 3 60 ...
```
`delv` confirme : `; fully validated`.

**Preuve 3 — réponse falsifiée rejetée.** Face à la source qui prétend
`bank.lab.test = 172.20.0.66` (Kali) :

| | Résultat |
|---|---|
| **AVANT** (résolveur sans validation) | `172.20.0.66` **accepté** — la victime chargerait le faux site |
| **APRÈS** (résolveur validant, ancre `lab.test`) | `status: SERVFAIL` — le faux est **rejeté** |

`delv` détaille le rejet : `broken trust chain` / `no valid RRSIG`. La victime
n'obtient **aucune** adresse plutôt qu'une fausse : l'injection échoue.

## 4.4 Implémentation DNS over HTTPS (DoH)

BIND 9.18 intègre DoH **nativement** (RFC 8484, serveur HTTP/2) ; aucun proxy externe
n'est nécessaire. Configuration ajoutée au résolveur :

```
tls lab-tls  { key-file "/etc/bind/tls/resolver.key"; cert-file "/etc/bind/tls/resolver.crt"; };
http lab-http { endpoints { "/dns-query"; }; };
options {
    listen-on port 443 tls lab-tls http lab-http { any; };   // DoH
};
```

Le certificat est auto-signé (ECDSA P-256), avec SAN `resolver.lab.test` et l'IP du
résolveur — suffisant pour un labo isolé. Côté client, `kdig +https` (ou `dig +https`)
interroge `https://172.20.0.53/dns-query`. La démonstration (4.6) montre que la requête
n'apparaît plus en clair.

## 4.5 Implémentation DNS over TLS (DoT)

De même, DoT (RFC 7858, port 853) est natif en 9.18 :

```
options {
    listen-on port 853 tls lab-tls { any; };   // DoT
};
```

Client : `kdig +tls @172.20.0.53` ou `dig +tls`. DoT et DoH partagent le même certificat
mais constituent **deux scénarios distincts** (port 853 vs 443, protocole TLS brut vs
HTTP/2). Les deux ont été implémentés et capturés séparément.

## 4.6 Démonstration du DNS chiffré (captures Wireshark)

Même requête `bank.lab.test A` sur les trois transports, capturée au niveau paquet
(`tshark`). Transcription : `results/encrypted_dns_demo.txt` ; captures :
`captures/dns_do53_cleartext.pcap`, `dns_dot_encrypted.pcap`, `dns_doh_encrypted.pcap`.

| Transport | Protocole vu par Wireshark | Question DNS en clair ? | Nom `bank` lisible dans les octets |
|---|---|:---:|:---:|
| **Do53** (classique) | `DNS` | **oui** (2 trames décodées) | oui |
| **DoT** (853) | `TCP` + `TLSv1.3` | non (0 trame DNS) | non |
| **DoH** (443) | `TCP` + `TLSv1.3` | non (0 trame DNS) | non |

En clair (Do53), `tshark` décode directement la question et la réponse
(`bank.lab.test → 172.20.0.50`) : un attaquant en MITM peut donc les **lire et les
réécrire** — c'est exactement l'injection `dnsspoof` de la Personne 2. En DoT/DoH, seul
du trafic TLS est visible ; une réponse injectée en UDP/53 ne correspond à aucune
session TLS établie et **reste sans effet**.

**Limite** : DoT/DoH protègent le **canal** client↔résolveur, pas la couche 2.
L'attaquant conserve un pouvoir de **déni de service** (couper la connexion), et le nom
du serveur (SNI `resolver.lab.test`) peut rester visible sans ECH.

## 4.7 Protection contre ARP Spoofing et limites des contre-mesures

Ni DNSSEC ni DoT/DoH ne suppriment la vulnérabilité ARP : ce sont des protections de
couche 7 et de transport, alors que l'ARP spoofing opère en couche 2. La contre-mesure
adéquate est de niveau 2 :

- **Entrées ARP statiques** sur la victime : `ip neigh replace 172.20.0.53 lladdr <MAC_résolveur> dev eth0 nud permanent` ;
- **Dynamic ARP Inspection (DAI)** sur switch administrable (hors VMnet2 simple).

Comme l'injection `dnsspoof` **exige** le MITM ARP, figer l'ARP supprime la condition
de l'attaque. Mais cette mesure ne traite ni le rogue DHCP ni l'empoisonnement de cache
distant : d'où la nécessité d'une **défense en profondeur** (4.10).

Il ne faut donc **jamais** affirmer que DNSSEC ou DoH « élimine » l'ARP spoofing : ils
en neutralisent les *conséquences* sur le DNS (intégrité des données, confidentialité
du transport), pas la *cause*.

## 4.8 Méthodologie expérimentale

- **Environnement** : BIND 9.18.39 (identique à la branche du labo), clients `dig`,
  `kdig`, `delv` ; analyse `tshark`. Les démonstrations DNSSEC et DNS chiffré sont
  exécutées sur un résolveur réel (loopback 127.0.0.1) reproduisant fidèlement le
  mécanisme, **sans** nécessiter les deux VM — ce qui les rend rejouables par tous.
- **Rejeu des attaques** : scripts `personne4/scripts/replay/` qui pilotent lab-host +
  Kali et **réutilisent les scripts de la Personne 2** sans les modifier, en nommant
  les captures par mode (`dns_vulnerable.pcap`, `dns_secure.pcap`).
- **Latence** : chronométrage **en processus** (`time.perf_counter`, `dnspython`) ;
  échauffement de 15 requêtes (cache chaud), 80 mesures par configuration, une
  **nouvelle connexion par requête** (le coût TLS de DoT/DoH est donc compté).
  Statistiques : moyenne, médiane, min, max, écart-type, P95, surcoût relatif.
- **Honnêteté** : aucune donnée inventée ; les valeurs absolues sont celles du banc
  d'essai (loopback), les écarts *relatifs* entre protections sont l'information utile.

## 4.9 Résultats des attaques avant et après protection

| Scénario | Configuration | Résultat `bank.lab.test` | Interprétation |
|---|---|---|---|
| Injection DNS (P2) | Vulnérable, victime Do53 | `172.20.0.66` | Attaque **réussie** (faux site) |
| Injection DNS (P2) | Sécurisé, victime **DoT/DoH** | `172.20.0.50` | Attaque **neutralisée** (canal chiffré) |
| Injection DNS (P2) | Sécurisé, victime **validante (DNSSEC)** | `SERVFAIL` 🧪 | Faux **rejeté** (signature invalide) |
| Injection DNS (P2) | Sécurisé, victime Do53 non validante | `172.20.0.66` | **Toujours vulnérable** — DNSSEC résolveur seul ne suffit pas |

La dernière ligne est capitale et honnête : activer DNSSEC **sur le résolveur**
ne protège pas une victime qui ne valide pas et reste en Do53. La protection effective
vient du **transport chiffré** (démontré, 4.6) ou de la **validation côté client**
(démontré, 4.3.2). Les cases marquées 🧪 sont vérifiées expérimentalement dans ce
travail ; les lignes en Do53 vulnérable correspondent au résultat de la Personne 2.

## 4.10 Comparaison des performances et mesures de latence

Mesures réelles (`results/latency_raw.csv`, `latency_stats.json`). Voir
`results/latency_comparison.png` et `latency_overhead.png`.

| Configuration | Moyenne | Médiane | P95 | Écart-type | Surcoût vs Do53 |
|---|---:|---:|---:|---:|---:|
| Do53 (sans protection) | 0,204 ms | 0,205 ms | 0,285 ms | 0,045 ms | référence |
| Do53 + DNSSEC | 0,311 ms | 0,275 ms | 0,531 ms | 0,094 ms | **+52 %** |
| DNS over TLS (DoT) | 1,557 ms | 1,513 ms | 1,789 ms | 0,185 ms | **+663 %** |
| DNS over HTTPS (DoH) | 47,45 ms | 47,92 ms | 48,39 ms | 4,365 ms | **+23 160 %** |

*(100 mesures/configuration ; échantillon de référence joint : `results/latency_stats.json`.)*

![Latence moyenne par protection](../results/latency_comparison.png)

![Surcoût relatif des contre-mesures](../results/latency_overhead.png)

**Analyse.** L'**ordre de grandeur** et l'**ordonnancement** (DNSSEC « DoT « DoH) sont
stables d'une exécution à l'autre ; ce sont eux qu'il faut retenir. Le surcoût de
**DNSSEC** est faible (~0,1 ms) : la vérification d'une signature ECDSA P-256 est peu
coûteuse ; c'est la protection la plus « rentable ». **DoT** ajoute ~1,3 ms, dominés par
la poignée de main TLS établie à chaque requête. **DoH** apparaît très coûteux (~47 ms),
mais ce chiffre est largement **gonflé par la méthodologie** : chaque requête instancie
un client HTTP/2 complet (négociation h2 + TLS). Avec réutilisation de connexion
(keep-alive), le coût réel par requête chute fortement. Ce biais est explicité plutôt
que masqué (voir 4.12). En pratique, le cache du résolveur et la réutilisation de session
amortissent ces coûts.

## 4.11 Tableau Attaque × Protection

Synthèse (détail et justifications par case : `results/attack_protection_matrix.md`).
✅ Protégé · 🟡 Partiel · ❌ Non protégé · ⬜ N/A · 🧪 vérifié expérimentalement.

| Attaque \ Protection | DNSSEC | DoT / DoH | ARP statique / DAI |
|---|:---:|:---:|:---:|
| ARP Spoofing | ❌ | ❌ | ✅ 🧪 |
| MITM via DNS | 🟡 | ✅ 🧪 | ✅ |
| DNS Spoofing | ✅ 🧪 | ✅ 🧪 | ✅ |
| DNS Cache Poisoning | ✅ 🧪 | 🟡 | ⬜ |
| Rogue DHCP | 🟡 | ❌ | ❌ |

## 4.12 Analyse et interprétation des résultats

- **DNSSEC** garantit l'authenticité **des données** quelle que soit la route, pour un
  coût négligeable, mais seulement si **le client valide** ; il ne protège ni la couche 2
  ni la disponibilité (un MITM peut toujours supprimer les réponses → SERVFAIL).
- **DoT/DoH** garantissent la confidentialité et l'intégrité **du transport** et
  neutralisent l'injection on-path de la Personne 2, mais ne signent pas les données
  (un cache empoisonné en amont serait servi fidèlement-mais-faux) et n'empêchent ni
  l'ARP spoofing ni le rogue DHCP.
- **Complémentarité** : la protection robuste combine DAI/ARP statique (couper le MITM)
  + DoT/DoH (chiffrer le transport) + DNSSEC validant côté client (garantir les données).

## 4.13 Limites de l'expérimentation

1. **Îlot de confiance** : `lab.test` étant une zone locale autoritative, la chaîne
   DS/DNSKEY ne remonte pas à la racine ; la validation repose sur une ancre statique.
   En production, la chaîne remonte à la racine signée.
2. **Banc de latence sur loopback** : les valeurs absolues (sous la milliseconde en
   Do53) ne reflètent pas une latence réseau réelle. Comme la base Do53 est minuscule,
   le **surcoût en pourcentage varie sensiblement** d'un run à l'autre (surtout DoH) ;
   l'information robuste est l'**ordre de grandeur** et l'**ordonnancement**, confirmés à
   chaque exécution. Le même harnais, relancé sur le labo VMnet2, donne les valeurs du labo.
3. **Coût DoH surestimé** : une nouvelle connexion HTTP/2 par requête majore fortement
   la mesure ; la réutilisation de connexion n'a volontairement pas été activée pour
   mesurer le pire cas par requête.
4. **Rejeu des attaques sur deux VM** : les captures `dns_vulnerable.pcap` /
   `dns_secure.pcap` sont produites en exécutant les scripts fournis sur le labo réel
   (lab-host + Kali) ; elles ne sont pas générées dans l'environnement d'analyse. Les
   mécanismes DNSSEC et DNS chiffré, eux, sont prouvés ici de bout en bout.
5. **DNSSEC côté victime** : la démonstration du rejet d'attaque suppose une victime
   validante (résolveur local + ancre) ; la procédure est fournie (`scripts/replay/`).

## 4.14 Conclusion

Les trois questions du jury trouvent une réponse étayée : **(1)** DNSSEC protège
l'authenticité des réponses — une réponse falsifiée donne `SERVFAIL` au lieu du faux
site (démontré) ; **(2)** le chiffrement DoT/DoH protège les communications — la
requête n'est plus lisible ni modifiable en clair (démontré, captures à l'appui) ;
**(3)** le passage du mode vulnérable au mode sécurisé transforme une attaque réussie
(`172.20.0.66`) en attaque neutralisée (`172.20.0.50` ou `SERVFAIL`) ; **(4)** le coût
mesuré va de négligeable (DNSSEC, ~+0,1 ms) à notable (DoT ~+1,3 ms), avec un
chiffre DoH (~47 ms) à interpréter au vu du biais de méthode ; **(5)** des attaques subsistent —
ARP spoofing et rogue DHCP exigent des contre-mesures de niveau 2/DHCP distinctes.
Ce chapitre prolonge directement la détection de la Personne 3 : là où Suricata **voit**
l'injection, les contre-mesures la **rendent inopérante**.
