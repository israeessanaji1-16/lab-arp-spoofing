#!/usr/bin/env bash
set -e
curl -fsS http://192.168.1.80:8000/Makefile -o /root/lab/Makefile
cd /root/lab
COMPOSE="docker compose" make check
