#!/usr/bin/env bash
# Run as root. Reload HAProxy after validation to pick up any changes.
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
install -m 0644 "$tmp/cloudflare.lst" /etc/haproxy/cloudflare.lst
