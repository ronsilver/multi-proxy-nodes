FROM alpine:3.21@sha256:48b0309ca019d89d40f670aa1bc06e426dc0931948452e8491e3d65087abc07d

RUN apk add --no-cache bind-tools socat bash \
    && rm -rf /var/cache/apk/*

COPY discovery.sh /discovery.sh
RUN chmod +x /discovery.sh

HEALTHCHECK --interval=30s --timeout=5s --retries=2 --start-period=15s \
    CMD pgrep -f discovery.sh > /dev/null || exit 1

CMD ["/discovery.sh"]
