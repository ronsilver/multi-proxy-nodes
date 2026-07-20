#!/bin/bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
HAPROXY_TEMPLATE="$ROOT_DIR/config/haproxy/haproxy.cfg.template"
HAPROXY_OUTPUT="$ROOT_DIR/config/haproxy/haproxy.cfg"
OUTPUT="${1:-docker-compose.yml}"

cp "$HAPROXY_TEMPLATE" "$HAPROXY_OUTPUT"
echo "Generated: $HAPROXY_OUTPUT"

cat >"$OUTPUT" <<'COMPOSE'
---
# Canonical compose file. Run `bash scripts/generate-compose.sh` to regenerate haproxy.cfg.
# Deploy: docker compose up -d --build --scale tor=N

x-tor-common: &tor-common
  build:
    context: ./config/tor
    dockerfile: Dockerfile
  restart: unless-stopped
  networks: [torpool]
  environment:
    - CONTROL_PASSWORD=${CONTROL_PASSWORD:?set CONTROL_PASSWORD in .env}
  tmpfs:
    - /var/lib/tor:uid=100,gid=101
    - /var/log/tor:uid=100,gid=101

services:
  tor:
    <<: *tor-common

  haproxy:
    build:
      context: ./config/haproxy
      dockerfile: Dockerfile
    container_name: haproxy
    restart: unless-stopped
    ports:
      - "${SOCKS_PORT:-1080}:1080"
      - "${STATS_PORT:-8404}:8404"
    environment:
      - STATS_PASSWORD=${STATS_PASSWORD:-changeme}
    networks: [torpool]

  rotator:
    build:
      context: ./config/rotator
      dockerfile: Dockerfile
    container_name: tor-rotator
    restart: unless-stopped
    environment:
      - CONTROL_PASSWORD=${CONTROL_PASSWORD}
      - TOR_SERVICE=tor
      - CONTROL_PORT=9051
      - ROTATE_INTERVAL=${ROTATE_INTERVAL:-60}
    networks: [torpool]

  discovery:
    build:
      context: ./config/discovery
      dockerfile: Dockerfile
    container_name: tor-discovery
    restart: unless-stopped
    environment:
      - HAPROXY_HOST=haproxy
      - HAPROXY_API_PORT=5555
      - TOR_SERVICE=tor
      - TOR_PORT=9050
      - DISCOVERY_INTERVAL=15
    networks: [torpool]

networks:
  torpool:
    driver: bridge
COMPOSE

# Validate generated compose file
if [ -n "${CONTROL_PASSWORD:-}" ] || [ -f .env ]; then
	if docker compose config >/dev/null 2>&1; then
		echo "Validated: docker compose config OK"
	else
		echo "ERROR: docker compose config failed" >&2
		exit 1
	fi
else
	echo "WARN: Skipping compose validation (no .env or CONTROL_PASSWORD)"
fi

echo "Generated: $OUTPUT"
echo ""
echo "Usage:"
echo "  docker compose up -d --build --scale tor=5"
echo "  curl -s -x socks5h://127.0.0.1:1080 https://check.torproject.org/api/ip"
