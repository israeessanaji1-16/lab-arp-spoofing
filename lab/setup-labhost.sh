#!/usr/bin/env bash
set -e
IFACE=$(ip -br link | awk '$1 == "ens49" {print $1}')
[ -n "$IFACE" ] || IFACE=$(ip -br link | awk '$3 ~ /00:0c:29:8a:4c:82/ {print $1}')
echo "=== Interface labo : $IFACE ==="

if command -v nmcli >/dev/null 2>&1; then
  nmcli con delete "Wired connection 1" || true
  nmcli con add type ethernet ifname "$IFACE" con-name lab-static ipv4.method manual ipv4.addresses 172.20.0.2/24 connection.autoconnect yes || true
  nmcli con up lab-static || true
else
  cat > /etc/netplan/99-lab.yaml <<EOF
network:
  version: 2
  ethernets:
    $IFACE:
      dhcp4: false
      addresses: [172.20.0.2/24]
EOF
  netplan apply
fi

echo "=== Adresses ==="
ip -br a
echo "=== Ping vers Kali ==="
ping -c2 -W1 172.20.0.66 || true

echo "=== Installation Docker ==="
apt-get update
apt-get install -y docker.io unzip curl make
mkdir -p /usr/local/lib/docker/cli-plugins
curl -fsSL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 -o /usr/local/lib/docker/cli-plugins/docker-compose || apt-get install -y docker-compose
chmod +x /usr/local/lib/docker/cli-plugins/docker-compose || true
systemctl enable --now docker
docker version --format 'Server={{.Server.Version}}'
docker compose version || docker-compose --version

echo "=== Recuperation du labo ==="
curl -fsS http://192.168.1.80:8000/lab.zip -o /root/lab.zip
unzip -o /root/lab.zip -d /root/lab

echo "=== Lancement des conteneurs ==="
cd /root/lab
if docker compose version >/dev/null 2>&1; then COMPOSE="docker compose"; else COMPOSE="docker-compose"; fi
MACVLAN_PARENT=$IFACE COMPOSE="$COMPOSE" make IFACE=$IFACE up

echo "=== Validation ==="
COMPOSE="$COMPOSE" make check
