# Labo ARP spoofing — Infrastructure

Dossier à copier sur **lab-host** (VM Ubuntu sous VMware). Il déploie le résolveur DNS,
le vrai site web et la victime sur un réseau **macvlan** partagé avec la VM Kali.

## 1. Plan d'adressage

| Machine | Rôle | IP |
|---|---|---|
| Kali (VM VMware) | Attaquant + faux serveur web | `172.20.0.66` |
| lab-host (VM Ubuntu) | Hôte Docker, interface `ens37` | `172.20.0.2` |
| `victim` (conteneur) | Client DNS/HTTP | `172.20.0.10` |
| `resolver` (conteneur) | BIND9, zone `lab.test` | `172.20.0.53` |
| `realweb` (conteneur) | Vrai site nginx | `172.20.0.50` |

Réseau VMware **VMnet2** : host-only, DHCP désactivé, `172.20.0.0/24`.

## 2. Prérequis VMware (à faire une fois)

1. *Virtual Network Editor* : créer **VMnet2**, type **Host-only**, décocher le DHCP,
   sous-réseau `172.20.0.0/24` (masque `255.255.255.0`).
2. Kali et lab-host : adaptateur 1 en **NAT** (pour `apt`), adaptateur 2 sur **VMnet2**.
3. Donner une IP statique à l'interface VMnet2 :
   - lab-host `172.20.0.2/24` (ex. `ens37`)
   - Kali `172.20.0.66/24` (ex. `ens37`)
4. Vérifier le nom de l'interface avec `ip a`, puis adapter `IFACE` / `parent` si besoin.

Exemple Netplan sur lab-host (à adapter) :

```yaml
network:
  version: 2
  ethernets:
    ens37:
      addresses: [172.20.0.2/24]
      dhcp4: false
```

## 3. Déploiement

```bash
cd lab
make IFACE=ens37 up
```

`make up` active le mode promiscuous sur l'interface parente (obligatoire pour macvlan),
puis lance Docker Compose. Si le nom de l'interface diffère :

```bash
MACVLAN_PARENT=ens36 make up
# ou
make IFACE=ens36 up
```

Autres commandes :

```bash
make down     # arrêter sans supprimer les volumes/configs
make reset    # down + suppression du réseau + up
make victim   # shell dans la victime
make check    # dig + curl + table ARP depuis la victime
make logs     # suivre les logs
make clean    # down + suppression de l'image victime
```

Le dossier est versionnable tel quel : `git init && git add . && git commit -m "lab arp"`.

## 4. Fichiers

```
lab/
├── docker-compose.yml      # réseau macvlan + 3 services
├── Makefile                # up / down / reset / victim / check
├── dns/
│   ├── named.conf          # BIND9 : écoute any, recursion, allow-query 172.20.0.0/24
│   └── db.lab.test         # zone lab.test, TTL 60, ns/bank/www
├── victime/Dockerfile      # Ubuntu 22.04 + dig, curl, tcpdump, ip neigh
├── web/index.html          # page du vrai site
└── scripts/check-kali.sh   # tests à lancer depuis Kali
```

## 5. Validation avant attaque

Depuis **Kali** :

```bash
bash scripts/check-kali.sh
# attendu : ping .10 et .53 OK, dig => 172.20.0.50, ip neigh contient .10/.50/.53
```

Depuis **lab-host** :

```bash
make check
# attendu : 172.20.0.50, page "VRAI SITE", table ARP avec les MAC macvlan
```

## 6. Pièges classiques

- lab-host ne peut pas pinguer ses propres conteneurs macvlan : c'est normal. Tester depuis
  Kali ou via `docker exec victim ...`.
- Le nom `ens37` varie selon les VM : toujours vérifier avec `ip a`.
- Sous Windows, lancer VMware Workstation en administrateur si les conteneurs ne répondent pas.
- Après l'attaque, activer `net.ipv4.ip_forward=1` sur Kali pour un MITM transparent, et
  faire écouter le faux site sur le port 80.
- Le réseau est host-only sans Internet pour les cibles : c'est un argument d'isolation
  à mentionner dans le rapport.

## 7. Plan B

Si macvlan pose problème : transformer la victime en VM Ubuntu légère sur VMnet2 et garder
Docker uniquement pour le résolveur et le vrai site.
