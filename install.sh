#!/bin/bash
# Turn an installed TurnKey Core 19 into a RustDesk server. Safe to run again:
# settings, web page and server key are kept.
#
# Syntax: bash install.sh [HOSTNAME]
set -euo pipefail

die() { echo "error: $*" >&2; exit 1; }
step() { echo; echo "== $*"; }

cd "$(dirname "$(readlink -f "$0")")"
[[ $EUID -eq 0 ]] || die "run install.sh as root"
grep -q '^VERSION_CODENAME=trixie$' /etc/os-release \
    || die "this needs TurnKey Core 19 (Debian 13)"
[[ -f /etc/turnkey_version ]] || die "this is not a TurnKey system"

for port in 80 443; do
    owner=$(ss -Hltnp "sport = :$port")
    [[ -z $owner || $owner == *'"nginx"'* ]] \
        || die "another program is using port $port: $owner"
done

step "Packages"
mapfile -t packages < <(grep -vE '^(#|$)' plan/main)
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends "${packages[@]}"

step "Files"
keep=(etc/rustdesk-server/appliance.conf var/www/rustdesk/index.html)
while IFS= read -r -d '' file; do
    file=${file#overlay/}
    [[ $file == */.gitkeep ]] && continue
    if [[ " ${keep[*]} " == *" $file "* && -e /$file ]]; then
        echo "kept /$file"
        continue
    fi
    # Decide from the content: copying from Windows loses the executable bit
    mode=0644
    if [[ $file == */plugins.d/*.py || $(head -c 2 "overlay/$file" | tr -d '\0') == '#!' ]]; then
        mode=0755
    fi
    install -D -o root -g root -m "$mode" "overlay/$file" "/$file"
done < <(find overlay -type f -print0)
install -d -m 0755 /var/www/rustdesk/download
systemctl daemon-reload

step "RustDesk server"
bash conf.d/main
/usr/lib/inithooks/firstboot.d/20regen-rustdesk-secrets
systemctl restart rustdesk-hbbs.service rustdesk-hbbr.service

step "Web server"
nginx -t
systemctl enable nginx.service
systemctl restart nginx.service

step "Firewall"
open_port() {
    local proto=$1 port=$2 rule file tool
    rule="-A INPUT -p $proto -m $proto --dport $port -j ACCEPT"
    for file in /etc/iptables/rules.v4 /etc/iptables/rules.v6; do
        [[ -f $file ]] || continue
        grep -qxF -- "$rule" "$file" && continue
        if grep -qxF -- '-A INPUT -i lo -j ACCEPT' "$file"; then
            sed -i "/^-A INPUT -i lo -j ACCEPT\$/a $rule" "$file"
        else
            echo "warning: add this rule to $file yourself: $rule" >&2
        fi
    done
    # Change the running rules only if the firewall is on
    for tool in iptables ip6tables; do
        grep -q '^-P INPUT DROP' <<<"$("$tool" -S INPUT 2>/dev/null)" || continue
        "$tool" -C INPUT -p "$proto" -m "$proto" --dport "$port" -j ACCEPT 2>/dev/null \
            || "$tool" -I INPUT -p "$proto" -m "$proto" --dport "$port" -j ACCEPT
    done
}
for port in 80 443 21115 21116 21117; do open_port tcp "$port"; done
open_port udp 21116
echo "open: TCP 80 443 21115-21117, UDP 21116"

step "Host name"
if [[ -n ${1:-} ]]; then
    /usr/lib/inithooks/bin/rustdesk.py --domain="$1"
elif [[ $(turnkey-rustdesk get DOMAIN) == www.example.com ]]; then
    echo "not set yet: turnkey-rustdesk set-domain HOSTNAME"
fi

step "Result"
turnkey-rustdesk info
echo
turnkey-rustdesk check || true
