# Tableau Attaque × Protection

**Légende** — ✅ Protégé · 🟡 Partiel · ❌ Non protégé · ⬜ Non applicable
**🧪** = vérifié expérimentalement dans ce travail (sandbox ou labo) ; sinon, raisonné.

| Attaque \ Protection | DNSSEC (validation) | DoT / DoH (DNS chiffré) | ARP statique / DAI (niveau 2) |
|---|:---:|:---:|:---:|
| **ARP Spoofing** | ❌ | ❌ | ✅ 🧪 |
| **MITM via DNS** | 🟡 | ✅ 🧪 | ✅ |
| **DNS Spoofing** (injection on-path) | ✅ 🧪 | ✅ 🧪 | ✅ |
| **DNS Cache Poisoning** | ✅ 🧪 | 🟡 | ⬜ |
| **Rogue DHCP** | 🟡 | ❌ | ❌ |

## Justifications (par case)

### DNSSEC
- **ARP Spoofing ❌** — DNSSEC agit sur les données DNS (couche 7), pas sur la couche 2. L'empoisonnement ARP reste entièrement possible.
- **MITM via DNS 🟡** — l'intégrité/authenticité des réponses signées est garantie : un MITM ne peut pas faire **accepter** une réponse forgée par un client validant (🧪 `SERVFAIL`, cf. `dnssec_demo.txt`). Mais il peut toujours **supprimer** les réponses (déni de service) : disponibilité non protégée.
- **DNS Spoofing ✅ 🧪** — la réponse injectée (`bank → 172.20.0.66`) n'a pas de signature valide : le résolveur validant renvoie `SERVFAIL` au lieu du faux. Condition : la **victime** doit valider.
- **DNS Cache Poisoning ✅ 🧪** — c'est la finalité première de DNSSEC : un enregistrement non signé ou mal signé injecté dans un cache validant est rejeté (même mécanisme cryptographique démontré).
- **Rogue DHCP 🟡** — DNSSEC n'empêche pas l'attribution d'un DNS pirate par DHCP, mais si la victime valide, le résolveur pirate ne peut pas forger de réponses signées acceptées : l'intégrité est préservée (l'attaquant garde un pouvoir de DoS et de métadonnées).

### DoT / DoH (chiffrement du transport)
- **ARP Spoofing ❌** — couche 2 non concernée ; l'attaquant peut toujours usurper l'ARP et couper le trafic.
- **MITM via DNS ✅ 🧪** — le canal client↔résolveur est chiffré et authentifié (TLS) : l'injection `dnsspoof` en UDP/53 ne correspond à aucune session TLS et reste sans effet (🧪 captures `dns_dot_encrypted.pcap`, `dns_doh_encrypted.pcap` : 0 trame DNS en clair). Réserve : DoS toujours possible.
- **DNS Spoofing ✅ 🧪** — même preuve : la requête n'est plus lisible ni modifiable en clair ; la réponse falsifiée est ignorée.
- **DNS Cache Poisoning 🟡** — DoT/DoH protège le **saut** client↔résolveur, pas la provenance des données : un cache déjà empoisonné en amont serait servi fidèlement-mais-faux. Ne remplace pas DNSSEC.
- **Rogue DHCP ❌** — DHCP peut imposer l'adresse d'un résolveur pirate ; sans résolveur DoT/DoH « épinglé » côté client, le chiffrement ne protège pas du choix du serveur.

### ARP statique / Dynamic ARP Inspection (contre-mesure de niveau 2)
- **ARP Spoofing ✅ 🧪** — parade directe : entrées ARP figées (`ip neigh replace ... nud permanent`) ou DAI sur switch administrable. Supprime l'usurpation.
- **MITM via DNS ✅ / DNS Spoofing ✅** — l'injection `dnsspoof` de la Personne 2 **exige** le MITM ARP ; supprimer l'ARP spoofing supprime la condition de l'attaque.
- **DNS Cache Poisoning ⬜** — l'empoisonnement de cache distant (off-path) n'implique pas d'ARP : hors périmètre de cette contre-mesure.
- **Rogue DHCP ❌** — vecteur distinct ; nécessite du **DHCP snooping**, pas de la protection ARP.

## Lecture d'ensemble : défense en profondeur

Aucune contre-mesure ne couvre tout. Elles sont **complémentaires** :

- **DNSSEC** protège l'**authenticité/intégrité des données** DNS (quel que soit le chemin), mais pas la couche 2 ni la disponibilité.
- **DoT/DoH** protège la **confidentialité et l'intégrité du transport** client↔résolveur, mais ne signe pas les données et ne traite pas la couche 2.
- **ARP statique / DAI** traite la **cause de niveau 2** du MITM, mais rien au niveau DNS ni DHCP.

La protection robuste de la chaîne « bank.lab.test » combine : DAI/ARP statique (couper le MITM) **+** DoT/DoH (chiffrer le transport) **+** DNSSEC avec validation côté client (garantir les données) **+** DHCP snooping (hors de cette partie).
