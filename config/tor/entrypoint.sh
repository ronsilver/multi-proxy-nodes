#!/bin/sh
set -eu

CONTROL_PASSWORD="${CONTROL_PASSWORD:?ERROR: CONTROL_PASSWORD env var required}"

echo "Generating HashedControlPassword..."
HASHED_PW=$(tor --hash-password "$CONTROL_PASSWORD" 2>/dev/null | tail -1)

if [ -z "$HASHED_PW" ]; then
	echo "ERROR: Failed to generate HashedControlPassword" >&2
	exit 1
fi

sed "s/{{HASHED_PW}}/${HASHED_PW}/" /etc/tor/torrc.template >/tmp/torrc

echo "Verifying Tor configuration..."
tor --verify-config -f /tmp/torrc

echo "Starting Tor..."
exec tor -f /tmp/torrc
