# Changelog

## [2.0.0] — Dynamic Service Discovery

### Added
- Dynamic backend management via HAProxy Runtime API (discovery container)
- DNS-based Tor replica resolution (replaces hardcoded `server torN` lines)
- `docker compose up --scale tor=N` support
- Rotator uses DNS resolution instead of static `TOR_HOSTS` list
- HAProxy stats socket on TCP :5555 (internal torpool network)

### Changed
- Architecture: N static `torN` services -> single `tor` service with dynamic scaling
- HAProxy: `haproxy.cfg.template` no longer contains `{{BACKEND_SERVERS}}` placeholder
- Tor containers: `USER tor` (Alpine system user) instead of custom `toruser`
- Volumes: `tmpfs` for `/var/lib/tor` (ephemeral, compatible with `--scale`)
- `generate-compose.sh`: no longer takes N argument (scaling via `--scale tor=N`)

### Removed
- `config/proxy-node/` — Privoxy/OpenRC/socat anti-pattern
- Hardcoded backend server lines in HAProxy config
- `config/rotator/run.sh` — `rotate.sh` now contains its own loop

## [1.0.0] — Initial Static Pool

### Added
- HAProxy + N Tor nodes (static `tor1`..`torN` with named volumes)
- Rotator sidecar with `SIGNAL NEWNYM` every 60s
- HashedControlPassword for ControlPort auth
- HAProxy TCP mode, `leastconn` balancing, `tcp-check` health checks
- Dedicated `torpool` Docker network
