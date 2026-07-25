#!/bin/bash
set -euo pipefail

HAPROXY_HOST="${HAPROXY_HOST:-haproxy}"
HAPROXY_API_PORT="${HAPROXY_API_PORT:-5555}"
TOR_SERVICE="${TOR_SERVICE:-tor}"
TOR_PORT="${TOR_PORT:-9050}"
INTERVAL="${DISCOVERY_INTERVAL:-15}"
BACKEND="tor_pool"

echo "[$(date -Iseconds)] Discovery started. API=${HAPROXY_HOST}:${HAPROXY_API_PORT}"

api() {
	echo "$1" | socat - "tcp:${HAPROXY_HOST}:${HAPROXY_API_PORT}" 2>/dev/null || true
}

list_servers() {
	# Format: srv_name srv_addr srv_op_state srv_admin_state
	api "show servers state ${BACKEND}" | awk '!/^#/ && NF>=5 {print $4, $5, $6, $7}' | sort -k2
}

while true; do
	# Resolve all Tor replica IPs (5 queries to beat DNS round-robin)
	all_ips=""
	for _ in $(seq 1 5); do
		ip=$(nslookup "$TOR_SERVICE" 127.0.0.11 2>/dev/null | awk '/^Address: / && !/127\.0\.0\./ {print $2}')
		if [ -n "$ip" ]; then
			all_ips="${all_ips}"$'\n'"${ip}"
		fi
	done
	ips=($(echo "${all_ips:-}" | sort -u | grep -v '^$' || true))

	if [ ${#ips[@]} -eq 0 ]; then
		echo "[$(date -Iseconds)] WARN: DNS returned 0 IPs — skipping deletion"
		sleep "$INTERVAL"
		continue
	fi

	# Get current backends
	current=$(list_servers)
	current_ips=$(echo "$current" | awk '{print $2}' | sort -u)

	added=0
	for ip in "${ips[@]}"; do
		if ! echo "$current_ips" | grep -qF "$ip" 2>/dev/null; then
			suffix=$(echo "$ip" | awk -F. '{print $3"-"$4}')
			name="tor-${suffix}"
			result=$(api "add server ${BACKEND}/${name} ${ip}:${TOR_PORT} check inter 10s fall 2 rise 1")
			# enable server (new servers start in maintenance mode)
			enable_result=$(api "enable server ${BACKEND}/${name}" 2>/dev/null || true)
			echo "[$(date -Iseconds)] ADD ${name} ${ip}:${TOR_PORT} — ${result} | ${enable_result}"
			added=$((added + 1))
		fi
	done

	deleted=0
	if [ -n "$current_ips" ]; then
		for current_ip in $current_ips; do
			found=0
			for ip in "${ips[@]}"; do
				if [ "$ip" = "$current_ip" ]; then
					found=1
					break
				fi
			done
			if [ "$found" = "0" ]; then
				# Get the server name for this IP
				name=$(echo "$current" | awk -v ip="$current_ip" '$2==ip {print $1}' | head -1)
				if [ -n "$name" ]; then
					admin_state=$(echo "$current" | awk -v ip="$current_ip" '$2==ip {print $4}' | head -1)
					# admin_state is a bitmask: 0=READY, 0x08=DRAIN, 0x02=MAINT
					if [ "${admin_state:-0}" -eq 0 ] 2>/dev/null; then
						api "set server ${BACKEND}/${name} state drain" 2>/dev/null || true
						echo "[$(date -Iseconds)] DRAIN ${name} ${current_ip}:${TOR_PORT} — no new connections"
					elif [ $((admin_state & 0x08)) -ne 0 ] 2>/dev/null; then
						api "disable server ${BACKEND}/${name}" 2>/dev/null || true
						echo "[$(date -Iseconds)] DIS ${name} ${current_ip}:${TOR_PORT} — transitioning to maintenance"
					else
						result=$(api "del server ${BACKEND}/${name}")
						echo "[$(date -Iseconds)] DEL ${name} ${current_ip}:${TOR_PORT} — ${result:-OK}"
						deleted=$((deleted + 1))
					fi
				fi
			fi
		done
	fi

	count=$(echo "$current" | wc -l | tr -d ' ')
	echo "[$(date -Iseconds)] Cycle: ${count} active, +${added} added, -${deleted} deleted"
	sleep "$INTERVAL"
done
