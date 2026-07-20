FROM alpine:3.21@sha256:48b0309ca019d89d40f670aa1bc06e426dc0931948452e8491e3d65087abc07d

RUN apk add --no-cache netcat-openbsd bash bind-tools \
    && rm -rf /var/cache/apk/*

COPY rotate.sh /rotate.sh
RUN chmod +x /rotate.sh

HEALTHCHECK --interval=90s --timeout=10s --retries=2 --start-period=10s \
    CMD pgrep -f rotate.sh > /dev/null || exit 1

CMD ["/rotate.sh"]
