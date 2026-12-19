# Rejeu des attaques — avant / après protection (à exécuter sur le labo réel)

> Ces scripts pilotent les **deux VM** (lab-host + Kali) sur le segment VMnet2.
> Ils n'ont **pas** été exécutés dans l'environnement d'analyse : ils produisent
> les captures authentiques quand **vous** les lancez sur le labo. Ils réutilisent
> les scripts d'attaque de la Personne 2 sans les modifier.

## Principe

On rejoue l'injection DNS de la Personne 2 (MITM ARP + `dnsspoof`) dans les deux
modes et on observe l'adresse obtenue par la victime pour `bank.lab.test` :

| | Victime en Do53 | Victime en DoT / DoH |
|---|---|---|
| **Mode vulnérable** | `172.20.0.66` (faux site) | — |
| **Mode sécurisé** | `172.20.0.66` (toujours injectable) | `172.20.0.50` (vrai site) |

Enseignement clé et honnête : activer DNSSEC **sur le résolveur** ne suffit pas à
protéger une victime qui ne valide pas — une réponse injectée en clair sur UDP/53
est acceptée avant la vraie. Ce qui bloque réellement l'injection `dnsspoof`, c'est
soit le **transport chiffré** (DoT/DoH : le canal n'est plus en UDP/53 clair), soit
la **validation DNSSEC côté victime** (voir plus bas).

## Procédure

**1. Mode vulnérable (référence)** — sur lab-host puis Kali :
```bash
bash personne4/scripts/replay/labhost_mode.sh vulnerable
sudo IFACE=eth1 bash personne4/scripts/replay/kali_replay_dns.sh vulnerable
# depuis lab-host :
bash personne4/scripts/replay/victim_check.sh do53     # -> 172.20.0.66 (attaque reussie)
```
Arrêter/restaurer avec les commandes affichées par le script Kali.

**2. Mode sécurisé** — sur lab-host puis Kali :
```bash
bash personne4/scripts/replay/labhost_mode.sh secure
sudo IFACE=eth1 bash personne4/scripts/replay/kali_replay_dns.sh secure
# depuis lab-host :
bash personne4/scripts/replay/victim_check.sh do53     # -> 172.20.0.66 (canal clair encore injectable)
bash personne4/scripts/replay/victim_check.sh dot      # -> 172.20.0.50 (injection sans effet)
bash personne4/scripts/replay/victim_check.sh doh      # -> 172.20.0.50 (injection sans effet)
```

Les captures sont nommées `dns_vulnerable.pcap` et `dns_secure.pcap` dans
`personne4/captures/` : comparez-les sous Wireshark (filtre `dns`, `tls`).

## Démontrer DNSSEC qui bloque l'attaque (validation côté victime)

Pour que DNSSEC rejette la réponse falsifiée sur le labo, la victime doit **valider**.
Reproduire l'îlot de confiance (cf. `scripts/20_demo_dnssec.sh`, déjà exécuté et
prouvé en local) : installer un résolveur validant sur la victime (`unbound` ou
`named`) avec l'ancre `lab.test` (DNSKEY du résolveur signé), puis rejouer
l'injection. Résultat attendu : `SERVFAIL` au lieu de `172.20.0.66`.
Les commandes exactes et la sortie obtenue figurent dans `results/dnssec_demo.txt`.
