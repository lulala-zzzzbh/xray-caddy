#!/bin/sh
set -e
/usr/local/bin/xray run -c /etc/xray/config.json &
exec /usr/local/bin/caddy run --config /etc/caddy/Caddyfile --adapter caddyfile
