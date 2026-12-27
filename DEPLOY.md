# Deploy your first five profiles

Use a fresh Ubuntu 24.04 or Debian 13 VPS with sudo, an existing domain and an Android phone with a recent [v2rayNG](https://github.com/2dust/v2rayNG/releases) supporting XHTTP. Commands run on the VPS unless marked **PC**. Keep your SSH connection open.

## 1. Pick your addresses

Replace these examples everywhere. Write the values down once.

| Name | One IPv4 | Two IPv4s |
|---|---|---|
| Direct IP for the phone | 203.0.113.10 | 203.0.113.10 |
| Origin IP for Cloudflare | 203.0.113.10 | 203.0.113.11 |
| XHTTP hostname | x.example.com | x.example.com |
| WebSocket hostname | ws.example.com | ws.example.com |

Run `ip -4 -br addr`. For two IPs, have your host configure the second address first. The template needs two distinct **local** addresses. With provider NAT, use the corresponding local addresses in HAProxy and public addresses on the phone and in DNS. If both map to one local address, use the single-IP template.

In your provider firewall, keep SSH accessible to you and allow inbound TCP 443. With two IPs, allow 443 on the origin IP only from [Cloudflare ranges](https://www.cloudflare.com/ips/). Apply the same policy in any active VPS firewall. Keep other inbound ports closed, including the panel, subscriptions, 8443 and 10443–10445. Check `sudo ss -lntp` first. If another service owns 443, resolve that conflict before continuing.

## 2. Install 3x-ui and open the panel privately

**3x-ui** is the dashboard. **Xray** handles connections. An **inbound** is a listening service. A **client** inside it is an account with a secret ID called a UUID.

```bash
sudo apt update
sudo apt install -y curl ca-certificates haproxy git python3 nano less openssl
git clone https://github.com/mh313-2/VPN-Configurations.git
cd VPN-Configurations
curl -fsSL https://raw.githubusercontent.com/MHSanaei/3x-ui/master/install.sh -o /tmp/3x-install.sh
less /tmp/3x-install.sh
sudo bash /tmp/3x-install.sh
```

Press **q** to leave the installer preview. Use the [official stable installer](https://github.com/MHSanaei/3x-ui/blob/main/docs/content/docs/en/guide/installation.mdx) once. Already installed? Skip the last three commands and back up your panel database first.

1. Choose SQLite and a panel port such as `2053` if asked. Choose **Skip SSL** for the SSH tunnel and **yes** to binding the panel to `127.0.0.1`. This address means “only on this machine”. Leave IP limits off for this setup because HAProxy forwards locally.
2. Save the generated username, password, actual port and random URL path privately. Use `sudo x-ui settings` to check the URL. Confirm the panel listens on loopback with `sudo ss -lntp`.
3. **PC**, second terminal or PowerShell. Replace the username, IP and remote port 2053 as needed. Leave this window open.

```bash
ssh -N -L 127.0.0.1:12053:127.0.0.1:2053 user@203.0.113.10
```

4. **PC browser**. If the printed path was `/abc123/`, open `http://127.0.0.1:12053/abc123/`. Use your actual path. SSH encrypts this connection. Log in and enable two-factor authentication in the panel security settings. Reopen the tunnel whenever you need the dashboard.

## 3. Create the direct inbound

In **Inbounds → Add**, choose **VLESS**. Set **Listen IP** to `127.0.0.1` for all three inbounds. Leave optional features at defaults. Use one enabled client with a fresh UUID per inbound. The client email field can be a unique label.

| Field | Profile 1 |
|---|---|
| Remark / port | Direct / `10444` |
| Transport / security | TCP (RAW) / REALITY |
| Target or Dest | `www.microsoft.com:443` as a starting example |
| Server Names / SNI | `www.microsoft.com` |
| Keys / Short IDs | Generate the X25519 pair and a short ID in the panel |
| Client label / Flow | phone-direct / `xtls-rprx-vision` |
| Fingerprint | chrome |

The **address** gets your phone to the VPS. **SNI** is the hostname in the TLS handshake that HAProxy reads. For REALITY, choose a reachable TLS 1.3 and HTTP/2 target whose certificate covers the name. Check from the VPS with `openssl s_client -connect www.microsoft.com:443 -servername www.microsoft.com -tls1_3 -alpn h2 </dev/null`. Look for `ALPN protocol: h2` and successful verification. If you change it, update the target, SNI, HAProxy and phone together.

Save with **Create**. Verify `sudo ss -lntp | grep 10444` shows Xray on loopback. The private key stays on the server.

## 4. Put HAProxy on public port 443

HAProxy reads SNI and sends each connection to the matching local port. It checks Cloudflare source IPs for both CDN names. These checks do not authenticate a specific Cloudflare account.

From the cloned directory, run the following. Pick **one** template.

```bash
sudo bash deploy/cloudflare-ips.sh
cp deploy/haproxy.cfg.example /tmp/vps-haproxy.cfg
# For TWO addresses only, replace the working copy with this one:
# cp deploy/haproxy-two-ips.cfg.example /tmp/vps-haproxy.cfg
nano /tmp/vps-haproxy.cfg
```

Replace every occurrence of `CF_XHTTP_HOST`, `CF_WS_HOST` and `REALITY_SERVER_NAME` with your three hostnames, without ports. For two addresses also replace every `DIRECT_IPV4` and `ORIGIN_IPV4` with the local IPs from step 1. Save with **Ctrl+O**, Enter, **Ctrl+X**.

On a fresh server, validate and install. If HAProxy already serves other apps, merge the frontend and backends into your existing configuration instead of replacing it.

```bash
sudo haproxy -c -f /tmp/vps-haproxy.cfg &&
sudo cp -n /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.before-vless &&
sudo install -m 0644 /tmp/vps-haproxy.cfg /etc/haproxy/haproxy.cfg &&
sudo systemctl enable --now haproxy &&
sudo systemctl reload haproxy
sudo ss -lntp | grep ':443 '
```

Expect HAProxy on 443. The two unused CDN backends can show DOWN until step 6. Refresh the IP list with the same script when Cloudflare changes its ranges, then validate and reload HAProxy.

**Test profile 1 now.** Expand Direct in 3x-ui and open the client's QR code. In v2rayNG tap **+ → Scan QR code**. Edit the imported profile with the pencil. Change **Address** to your direct public IP and **Port** to **443**. Check the SNI, public key, short ID and Vision flow against step 3. Save, select the profile, connect and accept Android's VPN prompt. Open a website and check the client's traffic counter increases. Stop here if this fails.

## 5. Connect your existing domain to Cloudflare

Continue only if your use is permitted under the [Cloudflare agreement §2.2.1(j)](https://www.cloudflare.com/terms/). Cloudflare terminates the phone's TLS connection and creates another encrypted connection to your VPS. It can see the HTTP traffic between those connections.

1. **Cloudflare dashboard → Add or onboard a domain**. Enter the root domain, such as `example.com`. Already active? Go to step 2 below. Otherwise compare imported records with your current DNS, including mail (MX and TXT), before changing anything. Follow [Cloudflare's onboarding guide](https://developers.cloudflare.com/fundamentals/manage-domains/add-site/), including DNSSEC handling. At your registrar replace the nameservers with the assigned pair. Wait for **Active**, then restore DNSSEC if previously enabled.
2. **DNS → Records → Add record**. Create two **A** records named `x` and `ws`, both pointing at the **origin public IP**. Select **Proxied** (orange cloud), TTL Auto, and save each. Leave existing website and mail records alone. The phone uses the direct IP for REALITY.
3. **SSL/TLS → Edge Certificates**. Wait for an active certificate covering both names. This is the certificate your phone sees.
4. **SSL/TLS → Origin Server → Create Certificate**. Choose Cloudflare-generated key and CSR, RSA and PEM. Cover both exact hostnames. Copy the certificate and private key separately before leaving the page. This pair belongs on the VPS only.
5. On the VPS create the files below. Paste each complete PEM block including BEGIN and END lines. Save each as in step 4.

```bash
sudo install -d -m 700 /etc/x-ui/origin
sudo nano /etc/x-ui/origin/cert.pem
sudo nano /etc/x-ui/origin/key.pem
sudo chmod 600 /etc/x-ui/origin/*.pem
sudo openssl x509 -in /etc/x-ui/origin/cert.pem -noout -dates -ext subjectAltName
```

6. Check both names and note the expiry date. The instructions assume the standard root-run Xray service. If running under a dedicated user, grant only that service read access. Never share the key or commit it.
7. **SSL/TLS → Overview → Configure**. Use **Full (strict)**. This can affect all existing proxied sites. If other origins lack valid certificates, scope the mode to the two names with a [Configuration Rule](https://developers.cloudflare.com/rules/configuration-rules/settings/) instead. Under **Network** enable **WebSockets**. If you have broad cache rules, bypass caching for these names. Check that neither path receives a browser challenge.

## 6. Add XHTTP and WebSocket on 443

Back in **3x-ui → Inbounds → Add**, do this twice. Keep **Listen IP** at `127.0.0.1`. Each column is a separate inbound.

| Panel field | Profile 2 | Profile 3 |
|---|---|---|
| Remark / port | XHTTP / `10445` | WS / `10443` |
| Protocol / transport | VLESS / XHTTP | VLESS / WebSocket |
| Client label / flow | phone-x / empty | phone-ws / empty |
| Host | x.example.com | ws.example.com |
| Path | `/xlink` | `/wslink` |
| Mode | auto | — |
| Security / SNI | TLS / x.example.com | TLS / ws.example.com |

Under **TLS → Certificates**, choose file paths. Enter `/etc/x-ui/origin/cert.pem` for the certificate and `/etc/x-ui/origin/key.pem` for the private key on **both** inbounds. Keep HTTP/1.1 available for WebSocket. Save each and check all three listeners with `sudo ss -lntp | grep -E '10443|10444|10445'`.

**On Android**, scan each client's QR as before. Edit the imported profiles:

- **2** — Address, SNI and HTTP Host all equal `x.example.com`. Port `443`, XHTTP mode `packet-up`, path `/xlink`.
- **3** — Address, SNI and HTTP Host all equal `ws.example.com`. Port `443`, WebSocket path `/wslink`.

Use your own hostnames. For both, select TLS, leave Flow empty, VLESS encryption `none` and **Allow insecure off**. Keep the respective imported UUID. Connect each separately and verify traffic in the matching panel row. A QR code is a credential. Recheck address and port after any reimport.

## 7. Add profiles 4 and 5 on 8443

**Why one rule works:** the phone connects to Cloudflare on 8443. Cloudflare connects to HAProxy on 443. HAProxy still sees the same hostname and chooses the same inbound.

1. In Cloudflare select your domain → **Rules → Overview → Create rule → Origin Rule**. Name it “Two hosts to port 443”.
2. Choose **Custom filter expression → Edit expression**. Replace the names below. Matching both hostnames on all ports also preserves the existing 443 behavior.

```text
(http.host in {"x.example.com" "ws.example.com"})
```

3. Under **Set origin parameters → Destination port**, choose **Rewrite to** and enter `443`. Leave Host, DNS and SNI unchanged. **Deploy**. If those names already serve other applications on other ports, use dedicated names first.
4. On Android duplicate **2** to make **4**, and **3** to make **5**. If there is no duplicate button, scan each QR again and repeat the client edits. Change only the profile label and connection port to **8443**. Keep the Host and SNI as bare names. No extra inbound, UUID or VPS firewall opening is needed.

## 8. Know where to look when something fails

| Symptom | First check |
|---|---|
| Panel unreachable | SSH tunnel still open, actual panel port and full random path |
| All five fail | HAProxy owns 443, firewall, then `sudo journalctl -u haproxy -u x-ui -n 40 --no-pager` |
| Direct only fails | Direct IP, target SNI in all three places, public key, short ID and flow |
| Cloudflare 521/522 | Origin IP, firewall, Cloudflare ranges and HAProxy listener |
| Cloudflare 525/526 | Origin TLS handshake, certificate names, expiry and key file access |
| One transport fails | Host, exact path, mode, UUID and correct inbound counter |
| Only 8443 fails | Origin Rule deployed, port restrictions in Cloudflare security events or on the access network |

For Iran, try each profile on mobile data and fixed broadband separately. Record whether it connects, loads a page and sustains a transfer. Keep 8443 only where it helps. A ping alone cannot verify the full path.

**Rollback** for the fresh install: restore the saved HAProxy file with `sudo cp /etc/haproxy/haproxy.cfg.before-vless /etc/haproxy/haproxy.cfg`, then `sudo haproxy -c -f /etc/haproxy/haproxy.cfg && sudo systemctl reload haproxy`. Disable the new inbounds and Origin Rule if retiring them. Remove only the two new DNS records.

[3x-ui REALITY](https://github.com/MHSanaei/3x-ui/blob/main/docs/content/docs/en/config/reality.mdx) · [Origin CA](https://developers.cloudflare.com/ssl/origin-configuration/origin-ca/) · [Origin Rules](https://developers.cloudflare.com/rules/origin-rules/create-dashboard/) · [HTTPS ports](https://developers.cloudflare.com/fundamentals/reference/network-ports/)
