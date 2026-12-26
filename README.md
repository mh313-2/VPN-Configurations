# Xray / 3x-ui dual-ingress configuration

This repository documents a **single-server, single-public-IP** deployment with two distinct Xray transports sharing public TCP 443:

- **Direct:** VLESS + REALITY + Vision.
- **Cloudflare-proxied:** VLESS + WebSocket + TLS, with the hostname orange-cloud proxied in Cloudflare.

A TCP SNI router (HAProxy in TCP mode) dispatches the TLS ClientHello to separate loopback-only Xray inbounds. HAProxy does not terminate TLS.

## Important correction

Two Xray inbounds cannot both bind independently to the same `IP:443`. The shared-port design works because **HAProxy alone owns public TCP 443**, then forwards each connection to a different local Xray port based on SNI.

This is a TCP/TLS SNI-routing design. It is not a generic way to multiplex arbitrary UDP or non-TLS protocols.

## Port plan

| Public port | Purpose |
|---|---|
| TCP 22 | SSH |
| TCP 80 | HTTP redirect / optional ACME HTTP-01 |
| TCP 443 | HAProxy SNI router: direct REALITY + Cloudflare WS/TLS |
| Existing panel ports | Keep 3x-ui management; firewall-restrict them |

Suggested local-only Xray ports:

| Loopback port | Xray inbound |
|---|---|
| 127.0.0.1:10443 | VLESS + WebSocket + TLS (Cloudflare origin) |
| 127.0.0.1:10444 | VLESS + REALITY + Vision (direct) |

Do not expose 10443 or 10444 publicly.

## Hostnames

Replace these placeholders before deployment:

- `CF_WS_HOST`: a hostname in your Cloudflare zone, with proxy status **Proxied** (orange cloud).
- `REALITY_SERVER_NAME`: one of the server names configured in the REALITY inbound and client profile. It is not the Cloudflare hostname.

Cloudflare's orange-cloud proxy supports HTTP(S) and WebSockets, not arbitrary TCP/UDP proxying. The Cloudflare path here is specifically WebSocket over HTTPS. Use an appropriate Cloudflare SSL/TLS mode (normally Full (strict)) and a valid origin certificate on the Xray WS/TLS inbound.

## HAProxy

See [deploy/haproxy.cfg.example](deploy/haproxy.cfg.example). HAProxy reads the ClientHello SNI and forwards:

- `CF_WS_HOST` → `127.0.0.1:10443`
- all other SNI values → `127.0.0.1:10444` (REALITY)

The default route is intentionally the direct REALITY inbound. If you prefer fail-closed behavior, replace the default backend with a reject backend and explicitly match each allowed REALITY server name.

## Configure 3x-ui / Xray

Create two separate inbounds in 3x-ui:

### 1. Cloudflare inbound

- Protocol: VLESS
- Listen address: `127.0.0.1`
- Port: `10443`
- Network: WebSocket
- Security: TLS
- WS path: choose a private, non-default path and use the same path in the client
- TLS certificate: valid certificate for `CF_WS_HOST`
- Client: unique UUID; encryption `none`

### 2. Direct inbound

- Protocol: VLESS
- Listen address: `127.0.0.1`
- Port: `10444`
- Network: TCP (raw TCP)
- Security: REALITY
- Flow: `xtls-rprx-vision`
- Configure REALITY destination, serverNames, private key and short IDs in 3x-ui
- Client: unique UUID; matching flow and REALITY public key/short ID

Keep the actual UUIDs, private key, short IDs, certificate paths, and domain names out of public commits. Store secrets only on the server and in clients' private subscription data.

## Cloudflare DNS and firewall

- Set `CF_WS_HOST` to **Proxied** in Cloudflare DNS.
- Do not proxy the REALITY server name; it must resolve directly to the origin IP for direct clients if you use a hostname there.
- Do not firewall-restrict public TCP 443 to Cloudflare IP ranges: that would also block direct REALITY clients.
- Restrict the 3x-ui panel ports to your own management IP or a private access path.
- Prefer DNS-01 certificate issuance if you want to avoid exposing additional HTTP challenge dependencies.

## Validation checklist

1. Confirm HAProxy is the only process listening on public TCP 443.
2. Confirm both Xray inbounds listen only on loopback.
3. Test the Cloudflare WS/TLS profile through the proxied hostname.
4. Test the REALITY profile directly using its configured server name.
5. Verify the panel is not publicly reachable.
6. Check logs for SNI routing and Xray inbound errors.
7. Test from the actual Iranian mobile and fixed-line operators you intend to support; Cloudflare reachability and direct reachability vary by ISP and can change.

## Scope and limitations

This is a deployment template, not a guarantee of reachability in Iran. Cloudflare proxying does not make a connection universally available, and direct REALITY can also be disrupted by network policy. Keep both profiles independent so either can be disabled or changed without altering the other.

Before applying on a live server, back up the 3x-ui database/configuration and verify which process currently owns ports 80, 443, and the panel ports.
