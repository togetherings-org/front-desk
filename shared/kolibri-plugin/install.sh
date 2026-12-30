# Our Kolibri plugin, front_desk. Sourced by install.sh. It isn't a choice of its own: it's there while a part needs it.
#
# Today that's the menu: a Home link in Kolibri's side menu, and telling the menu on the other apps' pages who is signed
# in to Kolibri, and signing them out. It goes in Kolibri's Python, in a folder of its own. Kolibri reads plugins when it
# starts, so it restarts when the plugin is added, changed, or taken out.
# shellcheck shell=bash disable=SC2154 # $here is install.sh's folder

if part_on MENU; then kp_needed=1; else kp_needed=0; fi

# The home page's name in the apps' own menus, so it isn't mistaken for the app's own "Home": the box's hostname (IIAB's
# iiab_hostname), each word capitalized, so kenema-school gives "Kenema School Home". Plain "Home" if there's none, or
# it's too long for a menu.
FD_HOME_NAME="${FRONT_DESK_MENU_HOME_NAME:-}"
if [[ -z $FD_HOME_NAME ]]; then
    kp_host="$(iiab_env FQDN)"
    kp_host="${kp_host%%.*}"
    for kp_word in ${kp_host//[^A-Za-z0-9]/ }; do FD_HOME_NAME+="${kp_word^} "; done
    FD_HOME_NAME+="Home"
    if [[ ${#FD_HOME_NAME} -gt 30 ]]; then FD_HOME_NAME="Home"; fi
fi
if [[ ${#FD_HOME_NAME} -gt 30 || $FD_HOME_NAME == *[\|\"\\]* ]]; then
    echo "FRONT_DESK_MENU_HOME_NAME must be 30 characters or fewer, without | \" or \\." >&2
    exit 1
fi

if kolibri_here; then
    echo "Kolibri plugin:"
    kp_before=$FD_CHANGED
    kp_dir="$(python3 -c 'import site; print(site.getsitepackages()[0])')/front_desk"
    kp_kolibri() { runuser -u kolibri -- env KOLIBRI_HOME=/library/kolibri kolibri "$@" >/dev/null 2>&1; }
    if [[ $kp_needed -eq 1 ]]; then
        for file in __init__.py kolibri_plugin.py urls.py build/front_desk.side_nav_stats.json \
            static/front_desk.side_nav/side_nav.js; do
            put_file "$kp_dir/$file" 644 < "$here/shared/kolibri-plugin/front_desk/$file" || true
        done
        put_file "$kp_dir/link.json" 644 < <(python3 -c 'import json, sys
print(json.dumps({"label": sys.argv[1], "url": "/home/"}))' "$FD_HOME_NAME") || true
        if ! kolibri_plugin_on front_desk; then
            if kp_kolibri plugin enable front_desk; then
                changed "turned it on"
            else
                echo "  couldn't turn it on: the menu can't show who is signed in" >&2
            fi
        fi
    elif [[ -d $kp_dir ]]; then
        kp_kolibri plugin disable front_desk || true
        rm -rf "$kp_dir"
        changed "took it out"
    fi
    if [[ $FD_CHANGED -ne $kp_before ]]; then restart_service kolibri; else echo "  up to date"; fi
fi
