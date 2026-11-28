#!/usr/bin/env bash
set -e
mkdir -p /etc/docker
echo eyJzdG9yYWdlLWRyaXZlciI6InZmcyJ9 | base64 -d > /etc/docker/daemon.json
echo "=== Driver Docker : $(docker info --format '{{.Driver}}') ==="
systemctl restart docker
echo "=== Driver apres redemarrage : $(docker info --format '{{.Driver}}') ==="
cd /root/lab
echo "=== make up ==="
MACVLAN_PARENT=ens49 COMPOSE="docker compose" make IFACE=ens49 up
echo "=== make check ==="
COMPOSE="docker compose" make check
