# xray-caddy

A minimal single-port container that runs [Xray-core](https://github.com/XTLS/Xray-core) behind [Caddy](https://github.com/caddyserver/caddy).

一个极简的单端口容器：在 Caddy 后面运行 Xray-core。

## Why / 为什么做这个

Many PaaS platforms (free tiers especially) give a service exactly **one** public
HTTPS port and terminate TLS at their gateway. That is fine for a plain Xray
inbound, but it leaves no room for a second HTTP endpoint — for example a
subscription URL that returns your node link plus traffic-usage headers
(`Subscription-Userinfo`) for clients like Shadowrocket.

很多 PaaS 平台（尤其是免费档）只给服务**一个**公开 HTTPS 端口，并在网关层
终结 TLS。单独跑 Xray 没问题，但没法再挂第二个 HTTP 接口——比如给
Shadowrocket 这类客户端返回节点链接和流量信息（`Subscription-Userinfo`
响应头）的订阅地址。

This image puts Caddy in front as a path-based splitter:

这个镜像把 Caddy 放在前面，按路径分流：

```
                        ┌─ /<secret-path>  → static response (subscription)
client ──HTTPS──► PaaS gateway ──HTTP──► Caddy :10000
                        └─ everything else → reverse proxy ──► Xray :10001
```

- Caddy listens on `10000` (the only exposed port).
- A secret path can return a static response, e.g. a base64 node link with
  `Subscription-Userinfo` headers.
- All other paths are reverse-proxied to Xray on `10001` over HTTP/2 cleartext
  (h2c), which XHTTP transport needs.

## What's inside / 镜像内容

| Component | Version | Source |
|---|---|---|
| Alpine Linux | 3.21 | base image |
| Xray-core | v26.11.9 | [XTLS/Xray-core releases](https://github.com/XTLS/Xray-core/releases) |
| Caddy | 2.10.2 | [caddyserver/caddy releases](https://github.com/caddyserver/caddy/releases) |

The image contains **no credentials and no config**. Both config files are
mounted at runtime, so the same public image works for anyone.

镜像里**不含任何凭据和配置**，两个配置文件都在运行时挂载，
所以同一个公开镜像谁都能用。

## Quick start / 快速开始

```bash
docker pull ghcr.io/lulala-zzzzbh/xray-caddy:latest

docker run -d --name xray-caddy \
  -p 10000:10000 \
  -v "$PWD/config.json:/etc/xray/config.json:ro" \
  -v "$PWD/Caddyfile:/etc/caddy/Caddyfile:ro" \
  -e USED_BYTES=0 \
  -e EXPIRE=1798732800 \
  ghcr.io/lulala-zzzzbh/xray-caddy:latest
```

On a PaaS that only allows image + port + mounted config files + env vars
(e.g. Hostly), fill in exactly those four things: this image, port `10000`,
the two files at the paths above, and the env vars your Caddyfile references.

在只允许填镜像、端口、挂载配置文件、环境变量的 PaaS 上（如 Hostly），
就填这四样：本镜像、端口 `10000`、上面两个文件路径、
以及你的 Caddyfile 里引用的环境变量。

## Example configs / 配置示例

Replace every placeholder (`<...>`) with your own values. Never commit real
credentials to a public repo.

把所有 `<...>` 占位符换成你自己的值。真实凭据不要提交到公开仓库。

### `config.json` (Xray, VLESS + XHTTP inbound on 10001)

```json
{
  "log": { "loglevel": "warning" },
  "inbounds": [
    {
      "port": 10001,
      "protocol": "vless",
      "settings": {
        "clients": [{ "id": "<your-uuid>" }],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "xhttp",
        "xhttpSettings": { "path": "/<your-xhttp-path>", "mode": "auto" }
      }
    }
  ],
  "outbounds": [{ "protocol": "freedom" }]
}
```

### `Caddyfile` (splitter on 10000 + subscription endpoint)

```caddyfile
:10000 {
	@sub path /<your-secret-path>
	handle @sub {
		header Content-Type "text/plain; charset=utf-8"
		header Subscription-Userinfo "upload=0; download={$USED_BYTES:0}; total=1099511627776; expire={$EXPIRE:1798732800}"
		header Profile-Title "My Node"
		header Profile-Update-Interval "24"
		respond "<base64-of-your-node-link>" 200
	}
	handle {
		reverse_proxy 127.0.0.1:10001 {
			transport http {
				versions h2c 2
			}
		}
	}
}
```

Notes:

- `USED_BYTES` / `EXPIRE` are read from env vars, so a cron job can update the
  displayed usage by redeploying with new values — no image rebuild needed.
- `total` above is 1 TiB in bytes; set it to your own quota.
- The matching client link looks like:
  `vless://<your-uuid>@<your-domain>:443?encryption=none&security=tls&type=xhttp&path=%2F<your-xhttp-path>&host=<your-domain>&sni=<your-domain>&mode=auto#My-Node`

## Build it yourself / 自己构建

```bash
docker build -t xray-caddy .
docker build --build-arg XRAY_VERSION=v26.11.9 --build-arg CADDY_VERSION=2.10.2 -t xray-caddy .
```

Pushes to `main` build and publish `ghcr.io/lulala-zzzzbh/xray-caddy:latest`
via GitHub Actions (see `.github/workflows/build.yml`).

## Security notes / 安全说明

- Keep the subscription path secret and unguessable; anyone who has it can
  read the node link inside. Treat it like a password.
- Keep real UUIDs, paths, and links out of git. Mount them at runtime only.
- This is a private, authenticated single-user setup. Do not run it as an
  open proxy, and check your platform's terms before deploying.
- TLS is expected to be terminated by the platform gateway in front of
  Caddy; inside the container everything is plain HTTP/h2c on loopback.

订阅路径要保密、不可猜，拿到它的人就能读到里面的节点链接，当密码对待。
真实 UUID、路径、链接不要进 git，只在运行时挂载。
这是私人带认证的单人用法，不要当开放代理跑，部署前先看平台条款。

## Limitations / 限制

- `linux/amd64` only (the Dockerfile downloads amd64 binaries).
- One Xray inbound, one Caddy site — deliberately minimal.
- If Xray exits, Caddy keeps running and proxied paths return 502; there is
  no supervisor inside the container. Restart the container/service to recover.

## License

MIT — see [LICENSE](LICENSE). Xray-core and Caddy are separate projects with
their own licenses (MPL-2.0 and Apache-2.0 respectively); this repo only
packages their official release binaries.
