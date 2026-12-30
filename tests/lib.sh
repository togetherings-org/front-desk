# Helpers for the tests: a pretend box, and a real nginx that serves it. Sourced by each test.
# shellcheck shell=bash
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
box="$(mktemp -d /tmp/front-desk-test.XXXXXX)"
export FD_ROOT="$box"
port="${TEST_PORT:-8088}"
conf="$box/etc/nginx/conf.d"
settings="$box/etc/front-desk/settings.conf"
www="$box/library/www/html"
jobs_started=()

cleanup() {
    web_stop
    for job in "${jobs_started[@]:-}"; do [[ -z $job ]] || kill "$job" 2>/dev/null || true; done
    rm -rf "$box"
}
trap cleanup EXIT
trap 'echo "FAILED: $0, line $LINENO: $BASH_COMMAND" >&2' ERR

fail() { echo "FAILED: $1" >&2; exit 1; }
gone() { for path in "$@"; do [[ ! -e $box$path ]] || fail "$path is still there"; done; }
there() { for path in "$@"; do [[ -e $box$path ]] || fail "$path isn't there"; done; }

# IIAB, as far as Front Desk looks at it: its own files are copies from a real box (IIAB 8.3).
mkdir -p "$box/etc/iiab/install-flags" "$conf" "$box/opt/admin/console" "$www/home" "$www/js-menu/menu-files/images"
touch "$box/etc/iiab/install-flags/iiab-complete"
printf 'LAN_IP=10.10.10.10\nFQDN=box.lan\n' > "$box/etc/iiab/iiab.env"
cp "$repo/tests/iiab/server.conf" "$box/etc/nginx/server.conf"
cp "$repo/tests/iiab/home/menu.json" "$www/home/menu.json"
cp -R "$repo/tests/iiab/home/menu-defs" "$www/js-menu/menu-files/"
printf '<html><head><script src="js/admin_console.js"></script></head><body>the console</body></html>\n' > "$box/opt/admin/console/index.html"

# set_to LINE...: the box's settings, in place of any before.
set_to() { mkdir -p "$(dirname "$settings")"; printf '%s\n' "$@" > "$settings"; }
install_it() { "$repo/install.sh" "$@"; }
# again: another run must change nothing.
again() {
    local out
    out="$(install_it)"
    grep -q "Nothing to change" <<< "$out" || { echo "$out"; fail "a second run changed something"; }
}
refused() { if install_it > /dev/null 2>&1; then fail "$1 should stop the installer"; fi; }

# web_start: serve the box with a real nginx, with its files' addresses moved into the pretend box.
web_start() {
    mkdir -p "$box/web/conf.d" "$box/web/sites" "$box/web/tmp"
    rm -f "$box/web/conf.d"/* "$box/web/sites"/*
    local file
    for file in "$conf"/*.conf; do
        sed -E "s#(alias|root) +/#\1 $box/#" "$file" > "$box/web/conf.d/$(basename "$file")"
    done
    cp "$box/etc/nginx/sites-enabled/"* "$box/web/sites/" 2>/dev/null || true
    sed -E -e "s#(alias|root) +/#\1 $box/#" -e "s#/etc/nginx/conf.d/#$box/web/conf.d/#" -e "s#listen 80;#listen 127.0.0.1:$port;#" \
        -e '/fastcgi_pass php;/d' -e 's#include fastcgi_params;#include /etc/nginx/fastcgi_params;#' \
        "$box/etc/nginx/server.conf" > "$box/web/server.conf"
    cat > "$box/web/nginx.conf" <<EOF
$([[ $EUID -ne 0 ]] || echo "user root;")
events {}
pid $box/web/nginx.pid;
error_log $box/web/error.log;
http {
    access_log off;
    client_body_temp_path $box/web/tmp; proxy_temp_path $box/web/tmp; fastcgi_temp_path $box/web/tmp;
    uwsgi_temp_path $box/web/tmp; scgi_temp_path $box/web/tmp;
    include /etc/nginx/mime.types;
    default_type text/html;
    include $box/web/sites/*;
    include $box/web/server.conf;
}
EOF
    nginx -t -q -e "$box/web/error.log" -c "$box/web/nginx.conf"
    nginx -e "$box/web/error.log" -c "$box/web/nginx.conf"
}
web_stop() {
    if [[ -f $box/web/nginx.pid ]]; then
        nginx -s stop -e "$box/web/error.log" -c "$box/web/nginx.conf" || true
        while [[ -f $box/web/nginx.pid ]]; do sleep 0.1; done
    fi
}
get() { curl -s -H 'Host: box.lan' "$@"; }
# shellcheck disable=SC2034 # the tests use it
web="http://127.0.0.1:$port"
# has TEXT < page: whether a page has this text in it. (It reads all of the page, so curl never sees a closed pipe.)
has() { local all; all="$(cat)"; [[ $all == *"$1"* ]] || { echo "$all" | head -40; fail "no \"$1\""; }; }
hasnt() { local all; all="$(cat)"; [[ $all != *"$1"* ]] || fail "\"$1\" shouldn't be there"; }

# stand_in PORT PYTHON: a small server in place of an app. PYTHON sets status, headers, and body from path and host.
stand_in() {
    python3 - "$1" "$2" <<'EOF' &
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        at = {"path": self.path, "host": self.headers["Host"], "sent": self.headers, "status": 200,
              "headers": {"Content-Type": "text/html"}, "body": "", "json": json}
        exec(sys.argv[2], at)
        self.send_response(at["status"])
        for name, value in at["headers"].items():
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(at["body"].encode())
    def log_message(self, *args):
        pass
HTTPServer(("127.0.0.1", int(sys.argv[1])), Handler).serve_forever()
EOF
    jobs_started+=($!)
    for _ in $(seq 50); do curl -s -o /dev/null "http://127.0.0.1:$1/" && return; sleep 0.1; done
    fail "the stand-in on port $1 didn't start"
}
