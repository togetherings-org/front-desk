# The menu: a small toolbar on every app's pages. Sourced by install.sh. Setting: FRONT_DESK_MENU.
#
# Apps have no way back to the home page except the browser's back button, and each keeps its own sign-in. The menu's
# script (menu.js, with shared/tiles.js put in) draws two buttons: Apps (the home page, and its groups of apps) and
# Account (who is signed in, and where, and settings for this device). It floats at the top of each app's pages, and
# sits in our home page's header. shared/pages.sh adds the script to the pages.
# Apps with a menu of their own also get a link in it, with the same name: Nextcloud and Moodle (below), and Kolibri
# (shared/kolibri-plugin).
# shellcheck shell=bash disable=SC2154 # $here and $FD_HOME_NAME come from install.sh and shared/kolibri-plugin

echo "Menu:"
mn_before=$FD_CHANGED
mn_script=/usr/local/share/front-desk/menu.js
mn_page=/etc/front-desk/page-scripts/menu
mn_nginx=/etc/nginx/conf.d/front-desk-menu.conf

# Where it sits on each app's pages: "app=left:N" or "app=right:N" (N in % or px), the app being the first part of its
# address (nextcloud, books, moodle, kolibri...); the center otherwise.
mn_positions="${FRONT_DESK_MENU_POSITIONS-bentopdf=right:4% nextcloud=right:10%}"
for mn_pos in $mn_positions; do
    if ! [[ $mn_pos =~ ^[a-z0-9_-]+=(left|right):[0-9]+(\.[0-9]+)?(%|px)$ ]]; then
        echo "FRONT_DESK_MENU_POSITIONS: \"$mn_pos\" isn't like nextcloud=right:20% or moodle=left:120px." >&2
        exit 1
    fi
done
# Whether it shows the signed-in person's first name (the default) or only its initial, by app, with "home" for the home
# page: "app=name" or "app=initial". Phones always show the initial.
mn_names="${FRONT_DESK_MENU_NAMES-}"
for mn_name in $mn_names; do
    if ! [[ $mn_name =~ ^[a-z0-9_-]+=(name|initial)$ ]]; then
        echo "FRONT_DESK_MENU_NAMES: \"$mn_name\" isn't like nextcloud=initial or home=name." >&2
        exit 1
    fi
done

if part_on MENU; then
    # The script, with the settings written in.
    put_file "$mn_script" 644 < <(python3 -c '
import json, sys
text = open(sys.argv[1], encoding="utf-8").read()
def pairs(words):
    return dict(p.split("=", 1) for p in words.split())
for name, was, value in (("LABEL", "\"Home\"", sys.argv[2]), ("POSITIONS", "{}", pairs(sys.argv[3])), ("NAMES", "{}", pairs(sys.argv[4]))):
    line = "  var %s = %s;" % (name, was)
    assert line in text
    text = text.replace(line, "  var %s = %s;" % (name, json.dumps(value, sort_keys=True)), 1)
line = "  // @include tiles.js\n"
assert line in text
sys.stdout.write(text.replace(line, open(sys.argv[5], encoding="utf-8").read(), 1))
' "$here/parts/menu/menu.js" "$FD_HOME_NAME" "$mn_positions" "$mn_names" "$here/shared/tiles.js") || true
    # Its version in the page's link, so browsers fetch it again whenever it changes.
    put_file "$mn_page" 644 <<< "all /front-desk/menu.js?v=$(sha256sum "$FD_ROOT$mn_script" | cut -c1-12)" || true
    put_nginx "$mn_nginx" <<EOF
# Front Desk (github.com/togetherings-org/front-desk): written by install.sh, don't edit.
location = /front-desk/menu.js {
    alias $mn_script;
    default_type application/javascript;
    expires 1h;
}
EOF
else
    remove_file "$mn_page" || true
    remove_file "$mn_script" || true
    remove_nginx "$mn_nginx"
fi

# Nextcloud: its official External sites app puts the link in its menu (once signed in) and at the foot of pages shared by
# link. The app comes from Nextcloud's app store, so it needs the internet the first time. Our links are the ones going to
# /home/; any others an admin added stay as they are.
mn_occ=/library/www/nextcloud/occ
if [[ -z $FD_ROOT && -f $mn_occ ]]; then
    mn_nc() { (cd "$(dirname "$mn_occ")" && sudo -u www-data php occ "$@"); }
    mn_sites="$(mn_nc config:app:get external sites 2>/dev/null || true)"
    if part_on MENU; then
        mn_want=on
        if ! mn_nc app:list --enabled 2>/dev/null | grep -q '^  - external:'; then
            if mn_nc app:install external >/dev/null 2>&1 || mn_nc app:enable external >/dev/null 2>&1; then
                changed "Nextcloud: added its External sites app"
            else
                echo "  Nextcloud: couldn't add its External sites app (it needs the internet the first time), skipped" >&2
            fi
        fi
    else
        mn_want=off
    fi
    if mn_new="$(python3 - "$mn_want" "$mn_sites" "$FD_HOME_NAME" <<'PY'
import json, sys
want, raw, name = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    sites = json.loads(raw) if raw.strip() else {}
except ValueError:
    sites = {}
if not isinstance(sites, dict):
    sites = {}
ours = {k: v for k, v in sites.items() if isinstance(v, dict) and v.get("url") == "/home/"}
others = {k: v for k, v in sites.items() if k not in ours}
links = []
if want == "on":
    for kind in ("link", "guest"):
        links.append({"name": name, "url": "/home/", "lang": "", "type": kind, "device": "",
                      "icon": "external.svg", "groups": [], "redirect": True})
if sorted(json.dumps(dict(v, id=0), sort_keys=True) for v in ours.values()) == \
   sorted(json.dumps(dict(v, id=0), sort_keys=True) for v in links):
    sys.exit(1)
next_id = max([int(k) for k in others if str(k).isdigit()] + [0]) + 1
for link in links:
    others[str(next_id)] = dict(link, id=next_id)
    next_id += 1
print(json.dumps(others))
PY
)"; then
        mn_nc config:app:set external sites --value="$mn_new" >/dev/null
        if [[ $mn_want == on ]]; then
            mn_nc config:app:set external max_site --value="$(python3 -c 'import json, sys
print(max(map(int, json.loads(sys.argv[1]) or [0])))' "$mn_new")" >/dev/null
            changed "Nextcloud: \"$FD_HOME_NAME\" in its menu and on shared pages"
        else
            changed "Nextcloud: took out its home links"
        fi
    fi
fi

# Moodle: its own "custom menu items" setting (Site administration > Appearance > Themes), set with Moodle's command-line
# tool. Our line is the one going to /home/; any others stay as they are.
mn_moodle=/opt/iiab/moodle
if [[ -z $FD_ROOT && -f $mn_moodle/admin/cli/cfg.php ]]; then
    mn_cfg() { sudo -u www-data php "$mn_moodle/admin/cli/cfg.php" "$@"; }
    mn_items="$(mn_cfg --name=custommenuitems 2>/dev/null || true)"
    mn_wanted="$(printf '%s\n' "$mn_items" | grep -v '|/home/[[:space:]]*$' || true)"
    if part_on MENU; then
        if [[ -n ${mn_wanted//[[:space:]]/} ]]; then mn_wanted=$'\n'"$mn_wanted"; else mn_wanted=""; fi
        mn_wanted="$FD_HOME_NAME|/home/$mn_wanted"
    fi
    if [[ $mn_items != "$mn_wanted" ]]; then
        mn_cfg --name=custommenuitems --set="$mn_wanted" >/dev/null
        if part_on MENU; then changed "Moodle: \"$FD_HOME_NAME\" in its top menu"; else changed "Moodle: took out its home link"; fi
    fi
fi
if [[ $FD_CHANGED -eq $mn_before ]]; then if part_on MENU; then echo "  up to date"; else echo "  off"; fi; fi
