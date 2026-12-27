# One VPS, three Xray inbounds, five Android profiles

**[Start lesson 1 →](DEPLOY.md)** You'll connect your phone to the VPS before touching your domain. Already have Direct working? [Jump to Cloudflare](DEPLOY.md#5-set-up-cloudflare).

## Why does the phone say 443 when the panel says 10444?

Follow one connection. Your phone reaches the VPS on **443**. HAProxy reads the hostname and forwards this direct connection to **10444** inside the VPS. Xray checks your account and carries the traffic. That's why you enter different ports on the phone and in 3x-ui.

For the Cloudflare profiles there's one more stop. Cloudflare accepts **443 or 8443** and connects to the VPS on **443** in both cases. Two of the five phone profiles reuse accounts you've already created.

## Keep this table handy

| Phone profile | Phone connects to | VPS receives | Xray listens on |
|---|---|---|---|
| 1 · REALITY + Vision | Direct IP:443 | Direct IP:443 | 127.0.0.1:10444 |
| 2 · XHTTP | x.example.com:443 | Origin IP:443 | 127.0.0.1:10445 |
| 3 · WebSocket | ws.example.com:443 | Origin IP:443 | 127.0.0.1:10443 |
| 4 · XHTTP | x.example.com:8443 | Origin IP:443 | Same as 2 |
| 5 · WebSocket | ws.example.com:8443 | Origin IP:443 | Same as 3 |

```mermaid
flowchart TD
    A[Android] -->|REALITY 443| H[HAProxy on VPS]
    A -->|HTTPS 443 or 8443| C[Cloudflare]
    C -->|HTTPS 443| H
    H -->|Target SNI| R[REALITY 10444]
    H -->|x.example.com| X[XHTTP 10445]
    H -->|ws.example.com| W[WebSocket 10443]
```

**One IP** is enough. The [single-IP template](deploy/haproxy.cfg.example) shares TCP 443 by hostname. **Two IPs** let you restrict the origin address to Cloudflare while keeping the direct address public. The [two-IP template](deploy/haproxy-two-ips.cfg.example) checks the destination address too. Both still depend on one VPS.

**Cloudflare eligibility.** Cloudflare provides reverse proxying, but its [Self-Serve Agreement §2.2.1(j)](https://www.cloudflare.com/terms/) restricts providing VPN or similar proxy services without express written permission. Use profiles 2–5 only with applicable permission. Profile 1 works independently.

**For Iran**, test on your own mobile and fixed networks. The 8443 profiles change only the phone-to-Cloudflare port. They share the same accounts and infrastructure as 2 and 3. Switching is manual. No port is guaranteed to work across operators.
