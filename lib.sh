# Helpers for install.sh and the parts. Sourced, not run.
# shellcheck shell=bash

FD_CHANGED=0
FD_NGINX_PENDING=0
FD_BACKUP="$(mktemp -d)"
trap 'rm -rf "$FD_BACKUP"' EXIT

# part_on NAME: whether a part is on (FRONT_DESK_NAME=yes). install.sh gives each one yes or no.
part_on() {
    local var="FRONT_DESK_$1"
    [[ ${!var:-no} == yes ]]
}

# iiab_env NAME [DEFAULT]: a value from IIAB's /etc/iiab/iiab.env, read without running it.
iiab_env() {
    local value
    value="$(sed -n "s/^$1=//p" "$FD_ROOT/etc/iiab/iiab.env" 2>/dev/null | tail -n 1)"
    echo "${value:-${2:-}}"
}

# calibre_web_address: where Calibre-Web is on this box, from IIAB's web server file for it: /books, unless
# calibreweb_url1 in IIAB's local_vars.yml says otherwise.
calibre_web_address() {
    local address
    address="$(sed -nE 's|^[[:space:]]*proxy_set_header[[:space:]]+X-Script-Name[[:space:]]+"(/[A-Za-z0-9_-]+)";.*|\1|p' \
        "$FD_ROOT/etc/nginx/conf.d/calibre-web-nginx.conf" 2>/dev/null | head -n 1 || true)"
    echo "${address:-/books}"
}

# kolibri_here: whether Kolibri is installed as IIAB installs it. Never in test mode.
kolibri_here() {
    [[ -z $FD_ROOT ]] && systemctl cat kolibri.service >/dev/null 2>&1
}

# kolibri_plugin_on NAME: whether one of Kolibri's plugins is turned on.
kolibri_plugin_on() {
    python3 -c 'import json, sys
p = json.load(open("/library/kolibri/plugins.json"))
sys.exit(not (sys.argv[1] in p.get("INSTALLED_PLUGINS", []) and sys.argv[1] not in p.get("DISABLED_PLUGINS", [])))' "$1" 2>/dev/null
}

# changed TEXT: say what changed, and count it.
changed() {
    echo "  $1"
    FD_CHANGED=$((FD_CHANGED + 1))
}

# put_file PATH MODE < content: write the file only if it's missing or different. True when it changed something.
put_file() {
    local path="$FD_ROOT$1" mode="$2" new
    new="$(cat)"
    if [[ -f $path && "$(cat "$path")" == "$new" && "$(stat -c %a "$path")" == "$mode" ]]; then
        return 1
    fi
    mkdir -p "$(dirname "$path")"
    printf '%s\n' "$new" > "$path"
    chmod "$mode" "$path"
    changed "wrote $1"
}

# remove_file PATH: remove a file of ours if it's there. True when it removed it.
remove_file() {
    local path="$FD_ROOT$1"
    [[ -e $path ]] || return 1
    rm -f "$path"
    changed "removed $1"
}

# keep_nginx PATH: keep a web server file as it was before this run, for nginx_apply to put back.
keep_nginx() {
    local name="${1//\//%}"
    [[ -e $FD_BACKUP/$name || -e $FD_BACKUP/$name.none ]] && return
    if [[ -e $FD_ROOT$1 ]]; then cp -p "$FD_ROOT$1" "$FD_BACKUP/$name"; else touch "$FD_BACKUP/$name.none"; fi
}

# put_nginx PATH < content, remove_nginx PATH: the same for one of our web server files. The web server
# takes them up at the next nginx_apply.
put_nginx() {
    local new
    new="$(cat)"
    keep_nginx "$1"
    if put_file "$1" 644 <<< "$new"; then FD_NGINX_PENDING=1; fi
}
remove_nginx() {
    keep_nginx "$1"
    if remove_file "$1"; then FD_NGINX_PENDING=1; fi
}

# nginx_apply: check the web server's settings and reload it, if ours changed. If nginx refuses them, put all our files
# back as they were before and stop, so the box keeps working, after a restart too.
nginx_apply() {
    local out file path
    [[ $FD_NGINX_PENDING -eq 1 ]] || return 0
    FD_NGINX_PENDING=0
    if [[ -n $FD_ROOT ]]; then
        echo "  (test mode: not reloading nginx)"
        return
    fi
    if ! out="$(nginx -t -q 2>&1)"; then
        echo "$out" >&2
        for file in "$FD_BACKUP"/*; do
            [[ -e $file ]] || continue
            path="$(basename "$file" .none)"
            path="${path//%//}"
            if [[ $file == *.none ]]; then rm -f "$path"; else cp -p "$file" "$path"; fi
        done
        echo "The web server doesn't accept these settings, so its files are back as they were." >&2
        exit 1
    fi
    if systemctl is-active -q nginx; then
        systemctl reload nginx
        echo "  reloaded nginx"
    fi
}

# restart_service NAME: restart a service that's turned on; skipped in test mode.
restart_service() {
    if [[ -n $FD_ROOT ]]; then
        echo "  (test mode: not restarting $1)"
    elif systemctl is-enabled -q "$1" 2>/dev/null; then
        systemctl restart "$1"
        echo "  restarted $1"
    fi
}

# reload_systemd: make systemd read changed unit files; skipped in test mode.
reload_systemd() {
    if [[ -z $FD_ROOT ]]; then systemctl daemon-reload; fi
}
