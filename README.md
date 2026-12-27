# Three VLESS profiles on one public TCP port

One VPS, one public IPv4 address and **TCP 443** serve three independent client profiles. HAProxy reads the TLS ClientHello server name (SNI) and passes the connection to Xray without terminating TLS.

| Profile | Client address on port 443 | SNI | Xray listener |
|---|---|---|---|
| Direct · REALITY + Vision | VPS IP or DNS-only hostname | `REALITY_SERVER_NAME` | `127.0.0.1:10444` |
| Cloudflare · XHTTP + TLS | `CF_XHTTP_HOST` | `CF_XHTTP_HOST` | `127.0.0.1:10445` |
| Cloudflare · WebSocket + TLS | `CF_WS_HOST` | `CF_WS_HOST` | `127.0.0.1:10443` |

Use XHTTP as the first Cloudflare option and WebSocket for compatibility. These are separate profiles with manual switching. All depend on the same VPS and HAProxy. Test each on your actual networks.

## 1. Prepare DNS and TLS

- Create two distinct **Proxied** Cloudflare A records pointing to the VPS, for example `x.example.com` and `ws.example.com`. Keep the existing WebSocket hostname when upgrading. Preserve the original Host and origin SNI for each. HAProxy cannot see encrypted URL paths.
- Use **Full (strict)** with valid origin certificates covering the two names. Configure certificate renewal and reload Xray after renewal. DNS-01 avoids needing port 80. Enable WebSockets and bypass caching for both transport paths, including XHTTP subpaths. Ensure the paths do not receive browser challenges.
- For REALITY, the client **address** reaches the VPS directly. The **serverName** matches a configured REALITY server name covered by the destination certificate. It does not need to resolve to the VPS. Keep it distinct from both Cloudflare names.

## 2. Configure Xray in 3x-ui

Back up the panel database and HAProxy config. Keep SSH available and restrict panel access to trusted management addresses. Check current listeners with `sudo ss -lntp`. Only HAProxy should own public TCP 443. Keep all three Xray listeners on loopback as shown above.

Use VLESS with a different UUID per profile and client encryption `none`. Keep credentials, private keys and subscription links out of Git.

| Setting | Direct | XHTTP | WebSocket |
|---|---|---|---|
| Network | TCP (raw) | xhttp | ws |
| Security | reality | tls | tls |
| Flow | `xtls-rprx-vision` | Empty | Empty |
| HTTP Host | — | `CF_XHTTP_HOST` | `CF_WS_HOST` |
| Path | — | Choose a base path | Keep or choose a WS path |
| Mode | — | Server `auto`, client `packet-up` | — |

Configure the REALITY destination, allowed server names, private key and short IDs on the server. Use the corresponding public key, short ID and allowed SNI on the client. For both Cloudflare inbounds install the matching certificate and key, match paths on client and server, and keep client certificate verification enabled. Use an XHTTP-capable Xray client and panel. Allow HTTP/1.1 at the origin even if the client uses HTTP/2 to Cloudflare.

**Check exported profiles.** Replace any loopback address and internal port with the client address from the first table and port **443**. Verify the SNI, Host, path and flow after subscription updates.

## 3. Configure HAProxy

Start from [deploy/haproxy.cfg.example](deploy/haproxy.cfg.example). Replace all three placeholders with bare hostnames. For multiple REALITY names, list them space-separated on the `reality_name` ACL. The example assumes a packaged HAProxy service with a haproxy user and group, and direct visibility of incoming source addresses.

Only Cloudflare source ranges may reach the two CDN backends. Leave TCP 443 open for direct REALITY clients. Unknown or absent SNI is rejected. Cloudflare IP filtering does not authenticate a specific zone or conceal the VPS IP from direct clients.

Install the [published Cloudflare ranges](https://www.cloudflare.com/ips/) before loading the configuration. Run this from a shell with curl and Python 3, and repeat when the ranges change.

```bash
(
  set -eu
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  for v in 4 6; do
    curl -fsS "https://www.cloudflare.com/ips-v$v" -o "$tmp/$v"
  done
  python3 - "$tmp" > "$tmp/cloudflare.lst" <<'PY'
import ipaddress, pathlib, sys
for version in (4, 6):
    lines = (pathlib.Path(sys.argv[1]) / str(version)).read_text().split()
    if not lines:
        raise SystemExit("Empty Cloudflare IP list")
    for line in lines:
        net = ipaddress.ip_network(line)
        if net.version != version or not net.is_global or net.prefixlen == 0:
            raise SystemExit("Unexpected network " + line)
        print(net)
PY
  sudo install -m 0644 "$tmp/cloudflare.lst" /etc/haproxy/cloudflare.lst
)
```

Merge the example into `/etc/haproxy/haproxy.cfg`, preserving unrelated services. Validate before reloading. Use start instead of reload for a stopped service.

```bash
sudo haproxy -c -f /etc/haproxy/haproxy.cfg && sudo systemctl reload haproxy
```

## 4. Verify and roll back

1. Confirm the listener addresses with `sudo ss -lntp`. Keep ports 10443–10445 inaccessible externally.
2. Connect each profile separately and transfer data in both directions. Check HAProxy logs for `xray_reality_direct`, `xray_cloudflare_xhttp` and `xray_cloudflare_ws` respectively. TCP health checks alone only confirm a listening socket.
3. From outside Cloudflare, run `openssl s_client -connect VPS_IP:443 -servername CF_XHTTP_HOST` with real values. Expect no certificate. Repeat for the WS name and an unknown name. Through proxied DNS both CDN profiles should work.
4. If either existing profile breaks, restore the previous HAProxy configuration and any changed Xray settings, validate and reload. The original REALITY and WebSocket loopback ports are unchanged.

References · [Xray XHTTP modes](https://github.com/XTLS/Xray-core/discussions/4113) · [REALITY](https://github.com/XTLS/REALITY) · [Cloudflare WebSockets](https://developers.cloudflare.com/network/websockets/) · [Full (strict)](https://developers.cloudflare.com/ssl/origin-configuration/ssl-modes/full-strict/)
