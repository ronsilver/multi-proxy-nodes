FROM haproxy:3.0-alpine@sha256:dee54db8b27cd6c21519ea4f0ba0604f3742e8e7369bc16fb5b69133dec3f47f

COPY haproxy.cfg.template /usr/local/etc/haproxy/haproxy.cfg

HEALTHCHECK --interval=15s --timeout=3s --retries=2 \
    CMD nc -z 127.0.0.1 1080 || exit 1
