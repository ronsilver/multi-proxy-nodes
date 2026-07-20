FROM alpine:3.21@sha256:48b0309ca019d89d40f670aa1bc06e426dc0931948452e8491e3d65087abc07d

RUN apk add --no-cache tor \
    && rm -rf /var/cache/apk/*

COPY torrc.template /etc/tor/torrc.template
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

USER tor

EXPOSE 9050 9051

HEALTHCHECK --interval=30s --timeout=10s --retries=3 --start-period=120s \
    CMD printf '\x05\x01\x00' | nc -w 3 127.0.0.1 9050 | od -An -tx1 | grep -q '05 00' || exit 1

ENTRYPOINT ["/entrypoint.sh"]
CMD ["tor"]
