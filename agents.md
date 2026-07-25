# agents.md — multi-proxy-nodes

## Project
SOCKS5 proxy pool: HAProxy + N Tor exit nodes in Docker. Dynamic service discovery via HAProxy Runtime API. DNS-based Tor replica resolution. Circuit rotation every 60s via SIGNAL NEWNYM.

## Architecture

```
Client (SOCKS5) -> HAProxy (TCP :1080, leastconn) -> tor (N replicas, SOCKS5 :9050)
                                                       ^
Discovery (every 15s) -> HAProxy Runtime API (:5555): add/enable/del backends dynamically
Rotator (every 60s)   -> DNS -> all replica IPs -> SIGNAL NEWNYM via ControlPort
```

## Key Files

| Path | Purpose |
|------|---------|
| `config/tor/Dockerfile` | Tor SOCKS5 node (alpine:3.21, USER tor) |
| `config/tor/entrypoint.sh` | Generates HashedControlPassword at startup, verifies config |
| `config/tor/torrc.template` | Tor config: SOCKSPort 9050, ControlPort 9051, MaxCircuitDirtiness 60 |
| `config/haproxy/Dockerfile` | HAProxy 3.0-alpine, TCP mode |
| `config/haproxy/haproxy.cfg.template` | Frontend :1080, backend tor_pool, stats :8404, Runtime API :5555 |
| `config/rotator/rotate.sh` | Resolves `tor` via DNS, sends AUTHENTICATE+SIGNAL NEWNYM to all replicas |
| `config/discovery/discovery.sh` | Resolves `tor` via DNS, diffs against HAProxy backends, adds/enables/deletes |
| `docker-compose.yml` | Canonical compose: `tor` (scalable), haproxy, rotator, discovery |
| `scripts/generate-compose.sh` | Regenerates `haproxy.cfg` from template + validates compose |
| `scripts/setup.sh` | One-shot deploy: .env -> compose -> build -> smoke test |
| `.env.example` | Template for required env vars |

## Conventions
- **Shell**: `#!/bin/bash`, `set -euo pipefail`, shellcheck clean
- **Docker**: single-process containers, HEALTHCHECK on every service
- **Secrets**: `.env` file, never hardcoded. HashedControlPassword generated at runtime
- **Scaling**: `docker compose up --scale tor=N` (not N static services)
- **Networking**: all services on isolated `torpool` bridge network

## Testing

```bash
# Build and deploy 3 nodes
docker compose up -d --build --scale tor=3

# Wait for Tor bootstrap (90-120s)
sleep 120

# Smoke test
curl -s --max-time 30 -x socks5h://127.0.0.1:1080 https://check.torproject.org/api/ip
# Expected: {"IsTor": true, "IP": "x.x.x.x"}

# Verify backends
docker compose exec discovery bash -c 'echo "show servers state tor_pool" | socat - tcp:haproxy:5555' | awk '!/^#/ && NF>0 {print $4, $5, "op=" $6}'
# Expected: 3 entries with op=2 (RUNNING)

# Dynamic scale
docker compose up -d --scale tor=5
sleep 30
# Re-run verify backends -> expect 5 entries

# Rotator check
docker compose logs rotator | grep "NEWNYM OK"

# HAProxy stats page
open http://localhost:8404/stats
# Auth: admin / ${STATS_PASSWORD:-changeme}
# (port defined in .env STATS_PORT, default 8404)
```

## Env Vars

| Var | Default | Purpose |
|-----|---------|---------|
| `CONTROL_PASSWORD` | **required** | Tor ControlPort auth password |
| `STATS_PASSWORD` | `changeme` | HAProxy stats page Basic Auth |
| `ROTATE_INTERVAL` | `60` | Seconds between circuit rotation cycles |
| `SOCKS_PORT` | `1080` | Host port for SOCKS5 proxy |
| `STATS_PORT` | `8404` | Host port for HAProxy stats |

## Known Limitations
- DNS round-robin at >5 replicas: Docker DNS may not return all IPs in 5 queries
- `tmpfs` loses Tor identity on `docker compose down` (bootstrap 30-120s on next up)
- No SOCKS5 auth on frontend :1080 -- restrict to localhost if exposed externally
- `CONTROL_PASSWORD` visible in `docker inspect` and `/proc/*/environ`
- DNS failure in discovery -> guard clause prevents backend deletion (WARN + skip)
- Stats socket TCP :5555 exposed on internal torpool network
- Base images pinned to specific digests -- rebuild periodically for security updates

## Decisions (ADRs)
1. **TCP SOCKS5, not HTTP + Privoxy** -- Tor speaks SOCKS5 natively. No translation layer needed.
2. **HAProxy Runtime API over DNS SRV** -- Docker DNS lacks SRV records. Runtime API via stats socket is simpler.
3. **tmpfs over named volumes for --scale** -- Docker Compose `--scale` doesn't auto-create per-replica named volumes. tmpfs is ephemeral, acceptable for dev.
4. **DNS polling (5 queries) over Docker events** -- Docker event API requires Docker socket access. DNS polling works without privileges.
5. **`USER tor` (system) over custom `toruser`** -- Alpine `tor` package creates `tor` user. Using it avoids UID/GID mismatch with tmpfs.
