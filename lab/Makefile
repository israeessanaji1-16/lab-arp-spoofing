IFACE ?= ens37
COMPOSE ?= docker compose
NETWORK ?= lab_labnet

.PHONY: up down reset victim check logs clean help

help:
	@echo "Cibles : up down reset victim check logs clean"
	@echo "  make IFACE=ens37 up   # active la promiscuité puis lance Docker Compose"

up:
	sudo ip link set $(IFACE) promisc on
	$(COMPOSE) up -d --build

down:
	$(COMPOSE) down

reset: down
	-docker network rm $(NETWORK)
	$(MAKE) IFACE=$(IFACE) up

victim:
	docker exec -it victim bash

check:
	@echo "--- Resolution DNS via le resolveur ---"
	docker exec victim getent hosts bank.lab.test
	@echo "--- Page du vrai site ---"
	docker exec victim curl -fsS http://172.20.0.50/ | head -n 3
	@echo "--- Table ARP de la victime ---"
	docker exec victim ip neigh
	@echo "--- Etat des conteneurs ---"
	$(COMPOSE) ps

logs:
	$(COMPOSE) logs -f

clean: down
	docker rmi lab-victim:22.04 || true
