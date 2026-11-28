#!/usr/bin/env bash
set -euo pipefail

IFACE="${IFACE:-eth1}"
DIR="$(dirname "$0")/../captures"
mkdir -p "$DIR"

case "${1:-}" in
  start)
    NAME="${2:?Il faut un nom de capture}"
    FILTER="${3:-arp or dns or port 67 or port 68}"
    nohup tcpdump -i "$IFACE" -nn -w "$DIR/${NAME}.pcap" "$FILTER" >/dev/null 2>&1 &
    echo $! > "$DIR/${NAME}.pid"
    echo "[+] Capture '$NAME' demarree (pid $!) -> $DIR/${NAME}.pcap"
    ;;
  stop)
    NAME="${2:?Il faut un nom de capture}"
    if [ -f "$DIR/${NAME}.pid" ]; then
      kill "$(cat "$DIR/${NAME}.pid")" 2>/dev/null || true
      rm -f "$DIR/${NAME}.pid"
    fi
    echo "[+] Capture '$NAME' arretee -> $DIR/${NAME}.pcap"
    ;;
  *)
    echo "Usage: $0 {start|stop} NOM [filtre]" >&2
    exit 1
    ;;
esac
