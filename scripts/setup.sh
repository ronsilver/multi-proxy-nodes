#!/bin/bash
set -euo pipefail

echo "=== Tor Proxy Pool Setup ==="

command -v docker >/dev/null 2>&1 || {
	echo "ERROR: docker not found"
	exit 1
}
docker compose version >/dev/null 2>&1 || {
	echo "ERROR: docker compose not found"
	exit 1
}

SKIP_BUILD=""
if [ "${1:-}" = "--skip-build" ]; then
	SKIP_BUILD="--no-build"
	shift
fi

N="${1:-10}"
echo "Nodes: $N"

# Check .env
if [ ! -f .env ]; then
	echo "ERROR: .env not found. Run: cp .env.example .env && edit CONTROL_PASSWORD" >&2
	exit 1
fi
if grep -q "CONTROL_PASSWORD=REPLACE_WITH_STRONG_PASSWORD" .env 2>/dev/null; then
	echo "ERROR: .env still has default CONTROL_PASSWORD. Edit .env first." >&2
	exit 1
fi
if grep -q 'STATS_PASSWORD=changeme' .env 2>/dev/null && [ "${2:-}" != "--skip-password-check" ] && [ "$N" != "0" ]; then
	echo "WARN: STATS_PASSWORD is still 'changeme'. Pass --skip-password-check to continue anyway." >&2
fi

set -a
source .env
set +a

bash scripts/generate-compose.sh

echo "Starting with $N Tor replicas..."
docker compose up -d ${SKIP_BUILD:---build} --scale tor="$N" 2>&1 | tail -5

echo "Waiting for Tor bootstrap (120s)..."
sleep 120

echo "=== Smoke Test ==="
RESULT=$(curl -s --max-time 30 -x socks5h://127.0.0.1:1080 https://check.torproject.org/api/ip 2>&1 || echo '{"error":"connection failed"}')
if echo "$RESULT" | grep -q '"IsTor":true'; then
	echo "PASS: Traffic exits through Tor"
else
	echo "FAIL: Not exiting through Tor. Response: $RESULT"
	echo "Check: docker compose logs tor | tail -20"
	exit 1
fi

echo ""
echo "HAProxy backends (via Runtime API):"
docker compose exec discovery bash -c 'echo "show servers state tor_pool" | socat - tcp:haproxy:5555' 2>/dev/null | awk '!/^#/ && NF>0 {print $4, $5, "op=" $6}' || echo "(may take a few seconds after bootstrap)"

echo ""
echo "Discovery service (last 3 lines):"
docker compose logs discovery --tail 3

echo ""
echo "Rotator (last 3 lines):"
docker compose logs rotator --tail 3

echo ""
echo "=== Done ==="
echo "SOCKS5 proxy: 127.0.0.1:${SOCKS_PORT:-1080}"
echo "Stats:        http://127.0.0.1:${STATS_PORT:-8404}/stats  (admin / ${STATS_PASSWORD:-changeme})"
echo ""
echo "Scale:        docker compose up -d --scale tor=15"
