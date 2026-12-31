# Sign in with Kolibri, 3 of 3: the box's other programs. Sourced by install.sh. Setting: FRONT_DESK_SIGN_IN.
#
# Kolibri is the sign-in provider (provider.sh); this adds programs to it as its
# clients and turns on signing in with Kolibri in each, so people use their Kolibri accounts there:
# - Calibre-Web (at IIAB's /books, or wherever the box has it): its OpenID Connect sign-in, in its settings database (as Admin > Edit Basic Configuration
#   would set it). IIAB's Calibre-Web doesn't have one; ours does (github.com/togetherings-org/calibre-web).
# - Nextcloud: its official OpenID Connect app (user_oidc), from Nextcloud's app store, so it needs
#   the internet the first time. It reads Kolibri's discovery document from the copy provider.sh's nginx
#   file makes, whose browser addresses have no name in them, so signing in works at whatever name
#   people use, as with Calibre-Web. The app is allowed to work over the box's plain HTTP. A Kolibri account whose username is already a Nextcloud
#   account (like Admin) can't take it over: it can't sign in with Kolibri.
# Each program gets its own client in Kolibri, with a random secret that only the box keeps
# (/etc/front-desk/kolibri-clients/), and its sign-in return addresses at every name in
# FRONT_DESK_SIGN_IN_HOSTS. FRONT_DESK_SIGN_IN_APPS picks the programs.
# Turning it off, or leaving a program out, turns signing in with Kolibri off there and takes its
# client out of Kolibri; accounts already made stay.
# shellcheck shell=bash disable=SC2154 # $here is install.sh's folder

echo "Sign in with Kolibri, the other apps:"
swk_before=$FD_CHANGED
swk_apps=" ${FRONT_DESK_SIGN_IN_APPS-books nextcloud} "
swk_library="$(calibre_web_address)"
# The names people reach the box by: its own, IIAB's box.lan, and its .local name on other networks.
swk_fqdn="$(iiab_env FQDN box.lan)"
swk_hosts="${FRONT_DESK_SIGN_IN_HOSTS:-}"
if [[ -z $swk_hosts ]]; then
    swk_hosts="$swk_fqdn"
    [[ $swk_fqdn == box.lan ]] || swk_hosts+=" box.lan"
    swk_hosts+=" ${swk_fqdn%%.*}.local"
fi
swk_kolibri_home=/library/kolibri
swk_secrets=/etc/front-desk/kolibri-clients
swk_state=/var/lib/front-desk
swk_cw_python=/usr/local/calibre-web-py3/.venv/bin/python3
swk_occ=/library/www/nextcloud/occ
swk_port="$(systemctl show kolibri -p Environment 2>/dev/null | grep -o 'KOLIBRI_HTTP_PORT=[0-9]*' | cut -d= -f2 || true)"
swk_port="${swk_port:-8009}"

# Is Kolibri a sign-in provider here (provider.sh)?
swk_provider=0
if kolibri_here && kolibri_plugin_on kolibri_oidc_provider_plugin; then swk_provider=1; fi

# swk_wanted APP: is signing in with Kolibri wanted for APP?
swk_wanted() {
    part_on SIGN_IN && [[ $swk_provider -eq 1 && $swk_apps == *" $1 "* ]]
}

# swk_secret ID: the client's secret, made the first time.
swk_secret() {
    if [[ ! -s $swk_secrets/$1 ]]; then
        mkdir -p "$swk_secrets"
        chmod 700 "$swk_secrets"
        (umask 077 && python3 -c 'import secrets; print(secrets.token_hex(32))' > "$swk_secrets/$1")
    fi
    cat "$swk_secrets/$1"
}

if [[ -n $FD_ROOT ]]; then
    echo "  (test mode: no programs to change)"
    return 0
fi
if [[ $swk_provider -eq 0 ]] && part_on SIGN_IN; then
    echo "  Kolibri isn't a sign-in provider yet (see above): it stays off in the programs" >&2
fi

# --- Kolibri's clients -------------------------------------------------------------------------
swk_json="$(mktemp)"
swk_kolibri_apps=""
for app in books nextcloud; do
    if swk_wanted "$app"; then
        swk_kolibri_apps+="$app "
        case $app in
            books) swk_secret calibre-web-books >/dev/null ;;
            nextcloud) swk_secret nextcloud >/dev/null ;;
        esac
    fi
done

if [[ $swk_provider -eq 1 ]]; then
    SWK_APPS="$swk_kolibri_apps" SWK_HOSTS="$swk_hosts" SWK_LIBRARY="$swk_library" python3 - "$swk_secrets" > "$swk_json" <<'PY'
import json, os, sys
apps = os.environ["SWK_APPS"].split()
hosts = os.environ["SWK_HOSTS"].split()
library = os.environ["SWK_LIBRARY"]
def uris(*paths):
    return ["http://%s%s" % (h, p) for h in hosts for p in paths]
clients = {
    "books": ("calibre-web-books", "Library", uris(library + "/login/oidc/authorized"), uris(library + "/login")),
    "nextcloud": ("nextcloud", "Nextcloud",
                  uris("/nextcloud/index.php/apps/user_oidc/code", "/nextcloud/apps/user_oidc/code"),
                  uris("/nextcloud/", "/nextcloud/index.php/login", "/nextcloud/login")),
}
want = {"add": [], "remove": []}
for app, (cid, name, redirect, logout) in clients.items():
    if app in apps:
        with open(os.path.join(sys.argv[1], cid)) as f:
            secret = f.read().strip()
        want["add"].append({"id": cid, "name": name, "secret": secret, "redirect": redirect, "logout": logout})
    else:
        want["remove"].append(cid)
print(json.dumps(want))
PY
    chown kolibri "$swk_json"
    chmod 600 "$swk_json"
    # Kolibri's commands can wipe its cache from under the running Kolibri (they clear the cache when
    # it's busy), so the step only runs one when the clients need changing, and restarts Kolibri after.
    swk_stamp_file=$swk_state/kolibri-clients-applied
    swk_stamp="$(sha256sum "$swk_json" | cut -c1-32)"
    swk_out="SWK-DONE"
    if [[ "$(cat "$swk_stamp_file" 2>/dev/null)" != "$swk_stamp" ]]; then
    swk_out="$(runuser -u kolibri -- env KOLIBRI_HOME="$swk_kolibri_home" SWK_JSON="$swk_json" kolibri shell 2>/dev/null <<'PY' || true
import json, os
from oidc_provider.models import Client, ResponseType
want = json.load(open(os.environ["SWK_JSON"]))
code, _ = ResponseType.objects.get_or_create(value="code", defaults={"description": "code (Authorization Code Flow)"})
for c in want["add"]:
    client, changed = Client.objects.get_or_create(client_id=c["id"], defaults={"name": c["name"]})
    for attr, value in (("name", c["name"]), ("client_secret", c["secret"]), ("client_type", "confidential"),
                        ("jwt_alg", "RS256"), ("require_consent", False), ("reuse_consent", True)):
        if getattr(client, attr) != value:
            setattr(client, attr, value)
            changed = True
    if client.redirect_uris != c["redirect"]:
        client.redirect_uris = c["redirect"]
        changed = True
    if client.post_logout_redirect_uris != c["logout"]:
        client.post_logout_redirect_uris = c["logout"]
        changed = True
    if changed:
        client.save()
    if sorted(client.response_types.values_list("value", flat=True)) != ["code"]:
        client.response_types.set([code])
        changed = True
    if changed:
        print("SWK-CHANGED " + c["id"])
for cid in want["remove"]:
    if Client.objects.filter(client_id=cid).delete()[0]:
        print("SWK-REMOVED " + cid)
print("SWK-DONE")
PY
)"
        if [[ $swk_out == *SWK-DONE* ]]; then
            mkdir -p "$swk_state"
            (umask 077 && echo "$swk_stamp" > "$swk_stamp_file")
        fi
        restart_service kolibri
    fi
    rm -f "$swk_json"
    if [[ $swk_out != *SWK-DONE* ]]; then
        echo "  couldn't update Kolibri's clients" >&2
    fi
    while read -r what cid; do
        case $what in
            SWK-CHANGED) changed "Kolibri: added or updated its client $cid" ;;
            SWK-REMOVED) changed "Kolibri: took out its client $cid" ;;
        esac
    done < <(grep -E '^SWK-(CHANGED|REMOVED) ' <<< "$swk_out" || true)
else
    rm -f "$swk_json"
fi
for cid in calibre-web-books nextcloud; do
    if [[ $cid == calibre-web-books ]]; then app=books; else app=nextcloud; fi
    if ! swk_wanted "$app" && [[ -f $swk_secrets/$cid ]]; then rm -f "$swk_secrets/$cid"; fi
done

# --- Calibre-Web ---------------------------------------------------------------------------------
# swk_calibre_web DB_FOLDER CLIENT_ID on|off: set its sign-in settings; prints "changed" if it did,
# or "none" if this Calibre-Web has no OpenID Connect sign-in.
swk_calibre_web() {
    local secret=""
    [[ $3 == on ]] && secret="$(cat "$swk_secrets/$2")"
    SWK_SECRET="$secret" "$swk_cw_python" - "$1/app.db" "$1/.key" "$2" "$3" "http://127.0.0.1:$swk_port/kolibri/" <<'PY'
import os, sqlite3, sys
from cryptography.fernet import Fernet
db_path, key_path, client_id, on, url = sys.argv[1:6]
db = sqlite3.connect(db_path)
cols = [r[1] for r in db.execute("PRAGMA table_info(settings)")]
if "config_oidc_login" not in cols:
    print("none")
    sys.exit()
row = db.execute("SELECT config_oidc_login, config_kolibri_login, config_kolibri_url, config_kolibri_link,"
                 " config_oidc_client_id, config_oidc_provider_name, config_oidc_client_secret_e FROM settings").fetchone()
if on == "on":
    fernet = Fernet(open(key_path, "rb").read())
    secret = os.environ["SWK_SECRET"]
    try:
        old = fernet.decrypt(row[6] if isinstance(row[6], bytes) else (row[6] or "").encode()).decode()
    except Exception:
        old = None
    if tuple(row[:6]) != (1, 0, url, "/kolibri/", client_id, "Kolibri") or old != secret:
        db.execute("UPDATE settings SET config_oidc_login = 1, config_kolibri_login = 0, config_kolibri_url = ?,"
                   " config_kolibri_link = '/kolibri/', config_oidc_client_id = ?, config_oidc_provider_name = 'Kolibri',"
                   " config_oidc_client_secret_e = ?", (url, client_id, fernet.encrypt(secret.encode()).decode()))
        db.commit()
        print("changed")
elif row[0]:
    db.execute("UPDATE settings SET config_oidc_login = 0")
    db.commit()
    print("changed")
PY
}

# Where each program signs in with Kolibri, for the menu's account list ("path|name|kind|address").
swk_list=""
swk_books=/library/calibre-web/config
if [[ -x $swk_cw_python && -f $swk_books/app.db && -f $swk_books/.key ]]; then
    if swk_wanted books; then want=on; else want=off; fi
    if ! swk_result="$(swk_calibre_web "$swk_books" calibre-web-books "$want")"; then
        echo "  Calibre-Web: couldn't change its sign-in settings" >&2
    elif [[ $swk_result == none ]]; then
        if [[ $want == on ]]; then
            echo "  Calibre-Web: this one can't sign in with Kolibri. Ours can: github.com/togetherings-org/calibre-web"
        fi
    else
        if [[ $swk_result == changed ]]; then
            if [[ $want == on ]]; then changed "Calibre-Web: \"Sign in with Kolibri\" on"; else changed "Calibre-Web: signing in with Kolibri off"; fi
            restart_service calibre-web
        fi
        if [[ $want == on ]]; then swk_list+="${swk_library#/}|Library|calibre-web|$swk_library/login/oidc"$'\n'; fi
    fi
fi

# --- Nextcloud -----------------------------------------------------------------------------------
if [[ -f $swk_occ ]]; then
    swk_nc() { (cd "$(dirname "$swk_occ")" && sudo -u www-data php occ "$@"); }
    swk_nc_added=$swk_state/nextcloud-user-oidc-added
    swk_nc_applied=$swk_state/nextcloud-kolibri-provider
    swk_nc_local=$swk_state/nextcloud-allow-local-remote-servers
    if swk_wanted nextcloud; then
        if ! swk_nc app:list --enabled 2>/dev/null | grep -q '^  - user_oidc:'; then
            if swk_nc app:enable user_oidc >/dev/null 2>&1 || swk_nc app:install user_oidc >/dev/null 2>&1; then
                mkdir -p "$swk_state"
                touch "$swk_nc_added"
                changed "Nextcloud: added its OpenID Connect sign-in app"
            else
                echo "  Nextcloud: couldn't add its OpenID Connect sign-in app (it needs the internet the first time), skipped" >&2
            fi
        fi
        if swk_nc app:list --enabled 2>/dev/null | grep -q '^  - user_oidc:'; then
            # Nextcloud may then fetch addresses on the box itself (Kolibri's).
            swk_local="$(swk_nc config:system:get allow_local_remote_servers 2>/dev/null || true)"
            if [[ $swk_local != true ]]; then
                mkdir -p "$swk_state"
                [[ -f $swk_nc_local ]] || printf '%s\n' "${swk_local:-unset}" > "$swk_nc_local"
                swk_nc config:system:set allow_local_remote_servers --value=true --type=boolean >/dev/null
                FD_CHANGED=$((FD_CHANGED + 1))
            fi
            # The box serves plain HTTP: the app refuses it unless allowed.
            if [[ "$(swk_nc config:app:get user_oidc allow_insecure_http 2>/dev/null || true)" != 1 ]]; then
                swk_nc config:app:set user_oidc allow_insecure_http --value=1 --type=boolean --lazy >/dev/null
                changed "Nextcloud: its sign-in app may use the box's plain HTTP"
            fi
            # A Kolibri account never takes over a Nextcloud account of the same name.
            if [[ "$(swk_nc config:system:get user_oidc soft_auto_provision 2>/dev/null || true)" != false ]]; then
                swk_nc config:system:set user_oidc soft_auto_provision --value=false --type=boolean >/dev/null
                FD_CHANGED=$((FD_CHANGED + 1))
            fi
            # Kolibri puts people's usernames and names in its user info, not in the sign-in token.
            if [[ "$(swk_nc config:system:get user_oidc enrich_login_id_token_with_userinfo 2>/dev/null || true)" != true ]]; then
                swk_nc config:system:set user_oidc enrich_login_id_token_with_userinfo --value=true --type=boolean >/dev/null
                FD_CHANGED=$((FD_CHANGED + 1))
            fi
            swk_discovery="http://127.0.0.1/front-desk/kolibri-openid-configuration"
            swk_sig="$( { echo "$swk_discovery"; sha256sum "$swk_secrets/nextcloud" | cut -c1-16; echo v1; } | sha256sum | cut -c1-16)"
            if [[ "$(cat "$swk_nc_applied" 2>/dev/null)" != "$swk_sig" ]] \
                || ! swk_nc user_oidc:providers --output=json 2>/dev/null | grep -q '"identifier": *"Kolibri"'; then
                swk_tmp="$(mktemp)"
                cp "$swk_secrets/nextcloud" "$swk_tmp"
                chown www-data "$swk_tmp"
                chmod 600 "$swk_tmp"
                if swk_nc user_oidc:provider Kolibri --clientid=nextcloud --clientsecret-file="$swk_tmp" \
                    --discoveryuri="$swk_discovery" --scope="openid profile" --unique-uid=0 \
                    --mapping-uid=nickname --mapping-display-name=name --check-bearer=0 --bearer-provisioning=0 \
                    --send-id-token-hint=1 >/dev/null 2>&1; then
                    mkdir -p "$swk_state"
                    echo "$swk_sig" > "$swk_nc_applied"
                    changed "Nextcloud: \"Log in with Kolibri\" on"
                else
                    echo "  Nextcloud: couldn't add Kolibri as its sign-in provider" >&2
                fi
                rm -f "$swk_tmp"
            fi
            swk_nc_id="$(swk_nc user_oidc:providers --output=json 2>/dev/null | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
except ValueError:
    sys.exit()
for p in data if isinstance(data, list) else [data]:
    if isinstance(p, dict) and p.get("identifier") == "Kolibri":
        print(p.get("id", ""))
' || true)"
            if [[ $swk_nc_id =~ ^[0-9]+$ ]]; then
                swk_list+="nextcloud|Nextcloud|nextcloud|/nextcloud/apps/user_oidc/login/$swk_nc_id"$'\n'
            fi
        fi
    else
        if swk_nc app:list --enabled 2>/dev/null | grep -q '^  - user_oidc:' \
            && swk_nc user_oidc:providers --output=json 2>/dev/null | grep -q '"identifier": *"Kolibri"'; then
            swk_nc user_oidc:provider:delete Kolibri --force >/dev/null 2>&1 \
                || swk_nc user_oidc:provider:delete Kolibri -n >/dev/null 2>&1 || true
            changed "Nextcloud: signing in with Kolibri off"
        fi
        rm -f "$swk_nc_applied"
        if swk_nc config:app:get user_oidc allow_insecure_http >/dev/null 2>&1; then
            swk_nc config:app:delete user_oidc allow_insecure_http >/dev/null 2>&1 || true
        fi
        if [[ -f $swk_nc_added ]]; then
            swk_nc app:disable user_oidc >/dev/null 2>&1 || true
            rm -f "$swk_nc_added"
            changed "Nextcloud: turned off its OpenID Connect sign-in app"
        fi
        # (Faya Spot's email on the box needs it as well.)
        if [[ -f $swk_nc_local && ! -f /var/lib/faya-spot/email/nextcloud-mail-added ]]; then
            if [[ "$(cat "$swk_nc_local")" == unset ]]; then
                swk_nc config:system:delete allow_local_remote_servers >/dev/null 2>&1 || true
            else
                swk_nc config:system:set allow_local_remote_servers --value="$(cat "$swk_nc_local")" --type=boolean >/dev/null 2>&1 || true
            fi
            rm -f "$swk_nc_local"
            FD_CHANGED=$((FD_CHANGED + 1))
        fi
    fi
fi

# --- The list for the menu ----------------------------------------------------------------
swk_list_file=/usr/local/share/front-desk/sign-in-with-kolibri.json
swk_list_nginx=/etc/nginx/conf.d/front-desk-sign-in-with-kolibri.conf
if [[ -n $swk_list ]]; then
    put_file "$swk_list_file" 644 < <(SWK_LIST="$swk_list" python3 -c '
import json, os
out = []
for line in os.environ["SWK_LIST"].splitlines():
    if line.strip():
        path, name, kind, address = line.split("|")
        out.append({"path": path, "name": name, "kind": kind, "signIn": address})
print(json.dumps(out, indent=2))
') || true
    put_nginx "$swk_list_nginx" <<EOF
# Front Desk (parts/sign-in/apps.sh): which programs sign in with Kolibri, for the menu.
location = /front-desk/sign-in-with-kolibri.json {
    alias $swk_list_file;
    default_type application/json;
    add_header Cache-Control "no-cache";
}
EOF
else
    remove_file "$swk_list_file" || true
    remove_nginx "$swk_list_nginx"
fi
nginx_apply

if [[ $FD_CHANGED -eq $swk_before ]]; then echo "  up to date"; fi
