#!/usr/bin/env bash
# A lancer depuis la VM Kali, avant l'attaque.
set -u

echo "=== Connectivite L2 ==="
ping -c2 172.20.0.10 || true   # victim
ping -c2 172.20.0.53 || true   # resolver

echo
echo "=== Resolution DNS ==="
getent ahostsv4 bank.lab.test | awk '{print $1; exit}'

echo
echo "=== Voisinage ARP (MAC des conteneurs macvlan) ==="
ip neigh

echo
echo "Attendu : 172.20.0.50 pour bank.lab.test et des entrees ARP pour .10/.50/.53."
