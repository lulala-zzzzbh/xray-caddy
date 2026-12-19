FROM alpine:3.21
ARG XRAY_VERSION=v26.11.9
ARG CADDY_VERSION=2.10.2
RUN apk add --no-cache ca-certificates curl unzip \
 && curl -fsSL -o /tmp/xray.zip "https://github.com/XTLS/Xray-core/releases/download/${XRAY_VERSION}/Xray-linux-64.zip" \
 && unzip -o /tmp/xray.zip xray -d /usr/local/bin \
 && curl -fsSL -o /tmp/caddy.tar.gz "https://github.com/caddyserver/caddy/releases/download/v${CADDY_VERSION}/caddy_${CADDY_VERSION}_linux_amd64.tar.gz" \
 && tar -xzf /tmp/caddy.tar.gz -C /usr/local/bin caddy \
 && chmod +x /usr/local/bin/xray /usr/local/bin/caddy \
 && rm -rf /tmp/xray.zip /tmp/caddy.tar.gz
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
EXPOSE 10000
ENTRYPOINT ["/entrypoint.sh"]
