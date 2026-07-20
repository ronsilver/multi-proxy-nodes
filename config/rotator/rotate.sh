#!/bin/bash
set -euo pipefail

CONTROL_PASSWORD="${CONTROL_PASSWORD:?ERROR: CONTROL_PASSWORD env var required}"
TOR_SERVICE="${TOR_SERVICE:-tor}"
CONTROL_PORT="${CONTROL_PORT:-9051}"

echo "[$(date -Iseconds)] Rotator started. Service=${TOR_SERVICE}"

while true; do
	all_ips=""
	for _ in $(seq 1 5); do
		ip=$(nslookup "$TOR_SERVICE" 127.0.0.11 2>/dev/null | awk '/^Address: / && !/127\.0\.0\./ {print $2; exit}')
		if [ -n "$ip" ]; then
			all_ips="${all_ips}"$'\n'"${ip}"
		fi
	done
	hosts=($(echo "${all_ips:-}" | sort -u | grep -v '^$' || true))

	success=0
	failed=0

	for host in "${hosts[@]}"; do
		response=$(printf 'AUTHENTICATE "%s"\r\nSIGNAL NEWNYM\r\nQUIT\r\n' "$CONTROL_PASSWORD" |
			nc -w 5 "$host" "$CONTROL_PORT" 2>/dev/null || true)

		if echo "$response" | grep -q "250 OK"; then
			echo "[$(date -Iseconds)] NEWNYM OK   ${host}"
			success=$((success + 1))
		else
			echo "[$(date -Iseconds)] NEWNYM FAIL ${host} (bootstrap pending?)" >&2
			failed=$((failed + 1))
		fi
	done

	echo "[$(date -Iseconds)] Rotation done: ${success} OK, ${failed} FAIL (${#hosts[@]} hosts)"
	sleep "${ROTATE_INTERVAL:-60}"
done
