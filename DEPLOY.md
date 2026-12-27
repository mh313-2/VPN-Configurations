# Your first connection, step by step

**Today's first goal is one working phone profile.** You can stop after lesson 4 and come back later. You won't change your domain until lesson 5.

| Lesson | You'll know it worked when… |
|---|---|
| [1 · Prepare](#1-prepare) | You know which IP belongs in each box |
| [2 · Open 3x-ui](#2-open-3x-ui) | You can log in from your PC |
| [3 · Create an inbound](#3-create-an-inbound) | Xray listens on 10444 |
| [4 · Connect your phone](#4-connect-your-phone) | The Direct traffic counter moves |
| [5 · Set up Cloudflare](#5-set-up-cloudflare) | Both names have working certificate coverage |
| [6 · Add two profiles](#6-add-two-profiles) | XHTTP and WebSocket each carry traffic on 443 |
| [7 · Try 8443](#7-try-8443) | You can compare two ports for each transport |

[Something went wrong?](#troubleshooting)

## 1. Prepare

Use a fresh Ubuntu 24.04 or Debian 13 VPS with sudo, an existing domain and an Android phone with a recent [v2rayNG](https://github.com/2dust/v2rayNG/releases) supporting XHTTP. You'll also need a PC with a terminal or Windows PowerShell. This walkthrough assumes a native installation and a VPS you administer.

**How to read the examples.** Suppose your domain is `mydomain.net`. Anywhere you see `x.example.com`, type `x.mydomain.net`. The numbers below are examples too. Copy your actual public IP from your hosting dashboard.

| Name | One IPv4 | Two IPv4s |
|---|---|---|
| Direct IP for the phone | 203.0.113.10 | 203.0.113.10 |
| Origin IP for Cloudflare | 203.0.113.10 | 203.0.113.11 |
| XHTTP hostname | x.example.com | x.example.com |
| WebSocket hostname | ws.example.com | ws.example.com |

Start with one IP if that's what you have. A second IP lets you restrict the Cloudflare side separately. The **origin** is simply the server Cloudflare connects to.

### PC · Open your first terminal

Replace `user` with your SSH login and the IP with your direct IP. Add `-p PORT` before the username if your SSH port is custom.

```bash
ssh user@203.0.113.10
```

After login, this terminal controls the VPS. Keep it open. Whenever this guide says **VPS**, type there.

### VPS · Check the addresses and ports

```bash
ip -4 -br addr
sudo ss -lntp
```

The first command shows addresses Linux can use. The second shows services waiting for connections. If a service already owns TCP 443, identify it before proceeding. Replacing an existing web server configuration could take your site offline.

<details>
<summary>Two IPs, or the public IP is missing from the list?</summary>

For two IPs, have your host configure the second address first. The template needs two distinct **local** addresses. With provider NAT, use the corresponding local addresses in HAProxy and public addresses on the phone and in DNS. If both map to one local address, use the single-IP template.

</details>

### Hosting dashboard · Firewall

- Keep SSH accessible to you. Allow incoming TCP **443** on the direct IP.
- **One IP:** leave 443 open to direct users. HAProxy will check the Cloudflare requests separately.
- **Two IPs:** on the origin IP allow 443 only from [Cloudflare's IP ranges](https://www.cloudflare.com/ips/).
- Apply the same policy to any active VPS firewall. Keep the dashboard, subscriptions, 8443 and 10443–10445 closed to the internet.

**Checkpoint:** You can log in by SSH, have a free 443 and know which IP to put on your phone.

## 2. Open 3x-ui

**3x-ui** is the dashboard. **Xray** handles connections. An **inbound** is a listening service. A **client** inside it is an account with a secret ID called a UUID.

### VPS · Install the tools

```bash
sudo apt update
sudo apt install -y curl ca-certificates haproxy git python3 nano less openssl
git clone https://github.com/mh313-2/VPN-Configurations.git
cd VPN-Configurations
```

If you reconnect later, return to this folder with `cd ~/VPN-Configurations`. If you already have 3x-ui, back up its database and skip the installer.

### VPS · Install 3x-ui once

Preview the [official installer](https://github.com/MHSanaei/3x-ui/blob/main/docs/content/docs/en/guide/installation.mdx). Press **q** to close the preview.

```bash
curl -fsSL https://raw.githubusercontent.com/MHSanaei/3x-ui/master/install.sh -o "$HOME/3x-install.sh"
less "$HOME/3x-install.sh"
```

Then run it.

```bash
sudo bash "$HOME/3x-install.sh"
```

| When asked | Choose | Why |
|---|---|---|
| Database | SQLite | No separate database service |
| Panel port | 2053 if available, or keep the generated one | This is only for administration |
| Panel SSL | Skip SSL **only with the private SSH setup below** | SSH will encrypt the connection |
| Bind to 127.0.0.1 | Yes | Only the VPS itself can reach the dashboard directly |
| IP limits | Off | Xray sees HAProxy's local connections |

Save the username, password, **actual panel port** and **random URL path** privately. Run `sudo x-ui settings` to check the URL. Use `sudo ss -lntp` to confirm the panel listens on `127.0.0.1`. If it shows `0.0.0.0`, keep the port firewalled and set the panel listen IP to loopback.

### PC · Open a second terminal

This command creates a private connection to the dashboard. Replace the SSH login and IP as before. Change **2053** to the actual panel port. Keep **12053** as the port you open on your PC.

```bash
ssh -N -L 127.0.0.1:12053:127.0.0.1:2053 user@203.0.113.10
```

A quiet terminal after login is normal. Leave it open. Closing this window disconnects the dashboard while Xray keeps running.

### PC browser · Log in

If your printed path was `/abc123/`, open `http://127.0.0.1:12053/abc123/`. Replace just the path. Log in and enable two-factor authentication in the security settings.

**Checkpoint:** You can see **Inbounds** in the dashboard. For future visits, reopen the second terminal and repeat the tunnel command.

## 3. Create an inbound

### 3x-ui · Inbounds → Add

**Transport** is how the data travels. **Security** controls the handshake. **Flow** is a client setting, so expand the client row if you cannot see it.

Choose **VLESS**. Use one enabled client with a fresh UUID. The client email field can be a unique label. Leave unrelated options at their defaults.

| Field | Profile 1 |
|---|---|
| Listen IP | `127.0.0.1` |
| Remark / port | Direct / `10444` |
| Transport / security | TCP (RAW) / REALITY |
| Target or Dest | `www.microsoft.com:443` as a starting example |
| Server Names / SNI | `www.microsoft.com` |
| Keys / Short IDs | Generate the X25519 pair and a short ID in the panel |
| Client label / Flow | phone-direct / `xtls-rprx-vision` |
| Fingerprint | chrome |

**Why two different names?** Your phone connects to your VPS IP. In the opening TLS message it also sends a name called **SNI**. HAProxy reads that name and picks the correct inbound. The REALITY target in the table is an external TLS site. You do not create a DNS record for it.

<details>
<summary>How to check the example target from the VPS</summary>

Choose a reachable TLS 1.3 and HTTP/2 target whose certificate covers the name. Check from the VPS with `openssl s_client -connect www.microsoft.com:443 -servername www.microsoft.com -tls1_3 -alpn h2 </dev/null`. Look for `ALPN protocol: h2` and successful verification. If you change it, update the target, SNI, HAProxy and phone together.

</details>

Click **Create**. Keep the private key on the VPS.

### VPS · Check your work

```bash
sudo ss -lntp | grep 10444
```

**Checkpoint:** Look for `127.0.0.1:10444`. If nothing appears, check the inbound is enabled and Xray is running. Your phone cannot reach this private port directly. Next we'll connect public 443 to it.

## 4. Connect your phone

### VPS · Give HAProxy the three names

HAProxy reads SNI and sends each connection to the matching local port. It checks Cloudflare source IPs for both CDN names. These checks do not authenticate a specific Cloudflare account. Download the [published ranges](https://www.cloudflare.com/ips/) using the included script. This step reads a public list and makes no changes to your domain.

```bash
cd ~/VPN-Configurations
sudo bash deploy/cloudflare-ips.sh
```

Choose **one** command. Both create a working copy you can edit safely.

**One IP**

```bash
cp deploy/haproxy.cfg.example ~/vps-haproxy.cfg
```

**Two IPs**

```bash
cp deploy/haproxy-two-ips.cfg.example ~/vps-haproxy.cfg
```

Now open your copy with `nano ~/vps-haproxy.cfg`. Replace every occurrence of each label. Keep the port suffix where it already appears.

| Find | Replace with | Example |
|---|---|---|
| `REALITY_SERVER_NAME` | Lesson 3 SNI | www.microsoft.com |
| `CF_XHTTP_HOST` | Planned XHTTP name | x.example.com |
| `CF_WS_HOST` | Planned WebSocket name | ws.example.com |
| `DIRECT_IPV4` (two IPs only) | Local address for direct traffic | 203.0.113.10 |
| `ORIGIN_IPV4` (two IPs only) | Local address for Cloudflare | 203.0.113.11 |

In nano use **Ctrl+W** to find text, **Ctrl+O** then **Enter** to save, and **Ctrl+X** to exit. Check for missed labels.

```bash
grep -En 'REALITY_SERVER_NAME|CF_XHTTP_HOST|CF_WS_HOST|DIRECT_IPV4|ORIGIN_IPV4' ~/vps-haproxy.cfg
```

**No output is good.** If you see a line, reopen the file and finish replacing the labels.

### VPS · Start routing

On a fresh server, validate and install. If HAProxy already serves other apps, merge the frontend and backends into your existing configuration instead of replacing it.

```bash
sudo haproxy -c -f ~/vps-haproxy.cfg &&
sudo cp -n /etc/haproxy/haproxy.cfg /etc/haproxy/haproxy.cfg.before-vless &&
sudo install -m 0644 ~/vps-haproxy.cfg /etc/haproxy/haproxy.cfg &&
sudo systemctl enable --now haproxy &&
sudo systemctl reload haproxy
sudo ss -lntp | grep ':443 '
```

Expect HAProxy on 443. The two unused CDN backends can show DOWN until lesson 6. Refresh the IP list with the same script when Cloudflare changes its ranges, then validate and reload HAProxy.

### Android · Make profile 1

1. **3x-ui:** expand the Direct inbound, find `phone-direct` and open its QR code. Keep it private. Anyone with the code has your account credentials.
2. **v2rayNG:** tap **+ → Scan QR code**, then the pencil beside the new profile. The panel knows its private listener. You know the public address.
3. Set **Address** to your direct public IP and **Port** to **443**. Name it `1 Direct 443`.
4. Keep the imported UUID, REALITY public key, short ID, SNI and Vision flow. Check them against lesson 3. Save, select the profile and tap Connect. Accept Android's VPN prompt.
5. Load a website and refresh the Direct client traffic counter in 3x-ui.

**Checkpoint:** If the page loads and the counter increases, you have a working connection. Save this profile unchanged while you try the others. [Troubleshoot here](#troubleshooting) if it fails.

## 5. Set up Cloudflare

Continue only if your use is permitted under the [Cloudflare agreement §2.2.1(j)](https://www.cloudflare.com/terms/). Cloudflare terminates the phone's TLS connection and creates another encrypted connection to your VPS. It can see the HTTP traffic between those connections.

### Cloudflare dashboard · Connect your domain

If the domain already shows **Active**, skip directly to the DNS records.

1. Choose **Add or onboard a domain**. Enter the root name, such as `example.com`.
2. Compare the scanned records with the old provider's DNS. Check your website and email records, especially MX and TXT. Follow the [DNSSEC migration instructions](https://developers.cloudflare.com/fundamentals/manage-domains/add-site/) before changing nameservers.
3. Sign in where you bought the domain. Replace its nameservers with the two assigned by Cloudflare. Wait for **Active** and restore DNSSEC if previously enabled.

### Cloudflare dashboard · DNS → Records → Add record

An **A record** connects a name to an IPv4 address. The **orange cloud** means the phone reaches Cloudflare first. Enter these rows separately and save each.

| Type | Name | IPv4 address | Proxy status | TTL |
|---|---|---|---|---|
| A | x | Your origin public IP | Proxied | Auto |
| A | ws | Your origin public IP | Proxied | Auto |

For one IP both rows use your direct IP. With two IPs both use the second IP. Leave unrelated records alone.

### Cloudflare dashboard · Understand the two certificates

| Connection | Certificate | Your job |
|---|---|---|
| Phone → Cloudflare | Edge certificate | Wait for **Active** under **SSL/TLS → Edge Certificates** |
| Cloudflare → VPS | Origin certificate | Create it below and install it on the VPS |

Go to **SSL/TLS → Origin Server → Create Certificate**. Choose Cloudflare-generated key and CSR, RSA and PEM. Include both full hostnames. Keep this page open until you have saved both blocks.

### VPS · Save the two blocks separately

Run each command separately. Paste the complete block including BEGIN and END lines. In nano save with **Ctrl+O**, **Enter**, **Ctrl+X**.

```bash
sudo install -d -m 700 /etc/x-ui/origin
sudo nano /etc/x-ui/origin/cert.pem
```

Paste **Origin Certificate** above. Then open the second file for **Private Key**.

```bash
sudo nano /etc/x-ui/origin/key.pem
```

Check permissions and certificate names.

```bash
sudo chmod 600 /etc/x-ui/origin/cert.pem /etc/x-ui/origin/key.pem
sudo openssl x509 -in /etc/x-ui/origin/cert.pem -noout -dates -ext subjectAltName
```

Check both names and note the expiry date. The instructions assume the standard root-run Xray service. If running under a dedicated user, grant only that service read access. Never share the key or commit it.

### Cloudflare dashboard · Finish TLS

- **SSL/TLS → Overview → Configure**. Use **Full (strict)**. This can affect all existing proxied sites. If other origins lack valid certificates, scope the mode to the two names with a [Configuration Rule](https://developers.cloudflare.com/rules/configuration-rules/settings/) instead.
- Under **Network** enable **WebSockets**. If you have broad cache rules, bypass caching for these names. Check that neither path receives a browser challenge.

**Checkpoint:** The domain and edge certificate are active, both records are orange, and the VPS certificate covers both names. You'll test the complete path in lesson 6.

## 6. Add two profiles

Work down **one column at a time**. Start with XHTTP, test it, then repeat for WebSocket. Each column gets its own UUID.

### 3x-ui · Inbounds → Add

| Panel field | Profile 2 | Profile 3 |
|---|---|---|
| Listen IP | 127.0.0.1 | 127.0.0.1 |
| Remark / port | XHTTP / `10445` | WS / `10443` |
| Protocol / transport | VLESS / XHTTP | VLESS / WebSocket |
| Client label / flow | phone-x / empty | phone-ws / empty |
| Host | x.example.com | ws.example.com |
| Path | `/xlink` | `/wslink` |
| Mode | auto | — |
| Security / SNI | TLS / x.example.com | TLS / ws.example.com |

Replace the example domain. Under **TLS → Certificates** select file paths for both inbounds.

| Field | File on your VPS |
|---|---|
| Certificate | `/etc/x-ui/origin/cert.pem` |
| Private key | `/etc/x-ui/origin/key.pem` |

Keep HTTP/1.1 available for WebSocket. Click **Create**.

### Android · Scan the new client QR and edit

| Field | Profile 2 | Profile 3 |
|---|---|---|
| Name | 2 XHTTP 443 | 3 WS 443 |
| Address, SNI and HTTP Host | x.example.com | ws.example.com |
| Port | 443 | 443 |
| Transport | XHTTP | WebSocket |
| Mode | packet-up | — |
| Path | /xlink | /wslink |

The **path** is the part after the hostname. It must match the inbound exactly. The server's XHTTP `auto` accepts the phone's `packet-up` mode.

Use your own hostnames. For both, select TLS, leave Flow empty, VLESS encryption `none` and **Allow insecure off**. Keep the respective imported UUID. Connect each separately and verify traffic in the matching panel row. A QR code is a credential. Recheck address and port after any reimport.

**Checkpoint:** After both work, you should have **three** inbounds. Run `sudo ss -lntp | grep -E '10443|10444|10445'` on the VPS to see their three local ports.

## 7. Try 8443

**Why one rule works:** the phone connects to Cloudflare on 8443. Cloudflare connects to HAProxy on 443. HAProxy still sees the same hostname and chooses the same inbound.

1. In Cloudflare select your domain → **Rules → Overview → Create rule → Origin Rule**. Name it “Two hosts to port 443”.
2. Choose **Custom filter expression → Edit expression**. Replace the names below. Matching both hostnames on all ports also preserves the existing 443 behavior.

```text
(http.host in {"x.example.com" "ws.example.com"})
```

3. Under **Set origin parameters → Destination port**, choose **Rewrite to** and enter `443`. Leave Host, DNS and SNI unchanged. **Deploy**. If those names already serve other applications on other ports, use dedicated names first.

### Android · Duplicate the two working profiles

| Copy | New label | Change this one connection setting |
|---|---|---|
| 2 XHTTP 443 | 4 XHTTP 8443 | Port → 8443 |
| 3 WS 443 | 5 WS 8443 | Port → 8443 |

If there's no duplicate button, scan the two QRs again and repeat lesson 6 using port 8443. Keep Host and SNI as bare names. No extra UUID, inbound or firewall opening is needed.

**Checkpoint:** Select profile 4, load a page and watch the **same counter as 2**. Repeat with 5 and 3. If 2 works and 4 fails, check the port rule before changing Xray.

## Troubleshooting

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
