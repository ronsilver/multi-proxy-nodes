FROM dockage/alpine:3.9-openrc

COPY ./config/socat/ /etc/init.d/socat
RUN chmod +x /etc/init.d/socat

RUN apk --no-cache --update add tor privoxy socat \
    && rm -rf /var/cache/apk/*

COPY config/torrc /etc/tor/torrc

RUN echo "forward-socks5 / 0.0.0.0:9050 ." >> /etc/privoxy/config \
    && sed -i 's/listen-address\s*127.0.0.1:8118/listen-address 0.0.0.0:8118/g' /etc/privoxy/config \
    && sed -i \
        -e 's/#SOCKSPort 192.168.0.1:9100/SOCKSPort 0.0.0.0:9050/g' \
        -e 's/#ControlPort 9051/ControlPort 9052/g' \
        /etc/tor/torrc \
    && rc-update add tor \
    && rc-update add privoxy \
    && rc-update add socat

EXPOSE 9050/tcp 9051/tcp 8118/tcp