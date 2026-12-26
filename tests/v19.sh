#!/bin/bash
# Works on the appliance and on a TurnKey Core turned into it by install.sh
set -euo pipefail

result=${TKL_TEST_RESULT:?}
state=/var/lib/rustdesk-server
fail() { echo "rustdesk: $*" >&2; exit 1; }

for unit in rustdesk-hbbs rustdesk-hbbr nginx; do
    systemctl --quiet is-active "$unit" || fail "$unit is not running"
    systemctl --quiet is-enabled "$unit" || fail "$unit is not enabled"
done
if grep -q rustdesk /etc/turnkey_version; then
    for hook in 20regen-rustdesk-secrets 40rustdesk; do
        grep -q "\[$hook\] successfully completed" /var/log/inithooks.log \
            || fail "first boot hook $hook did not complete"
    done
fi

# identity: readable only by the service
[ "$(stat -c '%U %a' $state/id_ed25519)" = "rustdesk 600" ] || fail "wrong key permissions"
for process in hbbs hbbr; do
    [ "$(ps -o user= -C $process)" = rustdesk ] || fail "$process does not run as rustdesk"
done

# direct connections first, and a limited relay
environment() { tr '\0' '\n' <"/proc/$(pgrep -o -x "$1")/environ"; }
environment hbbs | grep -qx 'ALWAYS_USE_RELAY=N' || fail "every session goes through the relay"
for key in TOTAL_BANDWIDTH SINGLE_BANDWIDTH LIMIT_SPEED; do
    environment hbbr | grep -qx "$key=$(turnkey-rustdesk get $key)" || fail "hbbr does not use $key"
done

# RustDesk protocol: ID server, relay, and refusal of clients without the key
# (not over 127.0.0.1, where hbbs and hbbr expect administration commands)
address=$(hostname -I | awk '{ print $1 }')
python3 - "$address" "$(<$state/id_ed25519.pub)" <<'P'
import socket, sys, time, uuid

HOST, KEY = sys.argv[1:]


def varint(n):
    out = b""
    while n > 127:
        out, n = out + bytes([n & 127 | 128]), n >> 7
    return out + bytes([n])


def field(number, value):
    if isinstance(value, int):
        return varint(number << 3) + varint(value)
    if isinstance(value, str):
        value = value.encode()
    return varint(number << 3 | 2) + varint(len(value)) + value


def frame(data):
    if len(data) < 64:
        return bytes([len(data) << 2]) + data
    return (len(data) << 2 | 1).to_bytes(2, "little") + data


def connect(port):
    s = socket.create_connection((HOST, port), 5)
    s.settimeout(5)
    return s


def receive(s):
    """The first message of a TCP connection, without its header"""
    data = b""
    while True:
        if data and len(data) >= (size := (data[0] & 3) + 1):
            length = int.from_bytes(data[:size], "little") >> 2
            if len(data) >= size + length:
                return data[size:size + length]
        part = s.recv(4096)
        if not part:
            return b""
        data += part


def check(ok, what):
    print(("ok   " if ok else "FAIL ") + what)
    if not ok:
        sys.exit(1)


udp = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
udp.settimeout(5)
udp.sendto(field(6, field(1, "tkltest01")), (HOST, 21116))
check(udp.recv(500)[0] == 7 << 3 | 2, "UDP 21116 answers a registration")

with connect(21115) as s:
    s.sendall(frame(field(20, field(1, 0))))
    check(receive(s)[:2] == varint(21 << 3 | 2), "TCP 21115 answers the NAT test")


def punch(key):
    with connect(21116) as s:
        s.sendall(frame(field(8, field(1, "tkltest99") + field(3, key))))
        return receive(s)


# failure (field 3): 3 is LICENSE_MISMATCH, 0 (omitted) is ID_NOT_EXIST
check(field(3, 3) in punch("wrong"), "TCP 21116 refuses a wrong key")
answer = punch(KEY)
check(answer[:1] == b"\x5a" and field(3, 3) not in answer, "TCP 21116 accepts the server key")


def relay(key):
    session, ends = str(uuid.uuid4()), []
    for _ in range(2):
        s = connect(21117)
        s.sendall(frame(field(18, field(1, "tkltest01") + field(2, session) + field(6, key))))
        ends.append(s)
        time.sleep(0.3)  # let hbbr pair them before any data
    try:
        ends[0].settimeout(2)
        ends[1].sendall(frame(b"hello"))
        return receive(ends[0]) == b"hello"
    except OSError:
        return False


check(relay(KEY), "TCP 21117 relays between two clients with the key")
check(not relay("wrong"), "TCP 21117 refuses a wrong key")
check(not relay(""), "TCP 21117 refuses clients without a key")
P

# web: page, downloads, redirect and WebSocket
web() { curl -ksS -m 10 -o /dev/null -w '%{http_code}' "$@" || true; }
[ "$(web https://127.0.0.1/)" = 200 ] || fail "no web page"
[ "$(web https://127.0.0.1/download/)" = 200 ] || fail "no download page"
[ "$(web http://127.0.0.1/)" = 302 ] || fail "HTTP is not redirected to HTTPS"
for path in id relay; do
    code=$(curl -ksS -m 2 --http1.1 -o /dev/null -w '%{http_code}' \
        -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
        -H 'Sec-WebSocket-Key: MDEyMzQ1Njc4OWFiY2RlZg==' "https://127.0.0.1/ws/$path" 2>/dev/null) || true
    [ "$code" = 101 ] || fail "/ws/$path: HTTP $code instead of 101"
done

# firewall: RustDesk and web ports open, the internal WebSocket ports closed
for file in /etc/iptables/rules.v4 /etc/iptables/rules.v6; do
    for rule in 'tcp --dport 80' 'tcp --dport 443' 'tcp --dport 21115' \
        'tcp --dport 21116' 'tcp --dport 21117' 'udp --dport 21116'; do
        grep -q -- "-m $rule -j ACCEPT" "$file" || fail "$file: $rule is not open"
    done
    ! grep -qE -- '--dport (21118|21119) ' "$file" || fail "$file opens the WebSocket ports"
done

# management command and Confconsole menu
turnkey-rustdesk info | grep -qF "$(<$state/id_ed25519.pub)" || fail "info does not show the key"
! turnkey-rustdesk set-domain 'not valid' 2>/dev/null || fail "invalid host name accepted"
python3 - <<'P'
import sys
sys.path.insert(0, "/usr/lib/confconsole")
import plugin
manager = plugin.PluginManager("/usr/lib/confconsole/plugins.d", {"console": None})
assert any(path.endswith("/rustdesk.py") for path in manager.path_map)
P

cat >"$result" <<EOF
package_source=official rustdesk/rustdesk-server GitHub release, pinned SHA-256
installed_version=$(dpkg-query -W -f='${Version}' rustdesk-server-hbbs)
runtime_checks=services, first boot key, ID server and relay protocol, key enforcement, web pages, WebSocket, firewall rules, management command, Confconsole plugin
EOF
