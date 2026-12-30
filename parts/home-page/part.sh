# The home page. Sourced by install.sh. Setting: FRONT_DESK_HOME_PAGE.
#
# Two parts:
# - Our own home page (home-page.*), which nginx serves at /home/ in place of IIAB's page
#   (IIAB's file stays as it is on disk): the box's name and logo (FRONT_DESK_HOME_PAGE_NAME and
#   FRONT_DESK_HOME_PAGE_LOGO), search across the box, the menu in its header (when it's on), and the apps in groups
#   that open and close. It reads IIAB's own menu (/library/www/html/home/menu.json), so the Admin
#   Console's menu editor still decides which apps it shows.
# - The starting groups, written into that menu once, the first time (home-groups.json, or FRONT_DESK_HOME_PAGE_GROUPS, by
#   home-groups.py): Learn, Library, Explore, Collaborate, and Administration, as IIAB's own
#   "tabs", with plainer titles for some apps' tiles (Lessons (Kolibri), Books, Files...) and tiles
#   for apps IIAB has none for (Videos, Games, PDF tools, Phone apps, Chat, AWStats, and Munin). Set once, then the admin's:
#   it keeps a fingerprint of what it wrote (/var/lib/front-desk/home-page/), and once the
#   menu or a tile is changed since (in the Admin Console, or by IIAB adding an app), it leaves it
#   alone. While it's still ours, Kiwix sites added to the box since are put in Library on the next run.
#   New apps IIAB adds go to its first group, Explore. To write the groups again anyway,
#   run: sudo ./install.sh --reset-home-groups (it keeps a copy of the menu as it was first).
#   CLAUDE.md lists this as a narrow exception to leaving IIAB's files alone: the menu is a file IIAB
#   expects the box's admin to change, and this only changes it while nobody else has.
# Turning it off puts back IIAB's page, and IIAB's menu and tiles as they were where nobody has
# changed them since.
# icons/README.md says whose each tile's picture is, and where it comes from.
# This runs last, so everything else has its tile.
# shellcheck shell=bash disable=SC2154 # $here is install.sh's folder

echo "Home page:"
hp_before=$FD_CHANGED
hp_name="${FRONT_DESK_HOME_PAGE_NAME:-Internet in a Box}"
if [[ ${#hp_name} -gt 40 ]]; then
    echo "FRONT_DESK_HOME_PAGE_NAME must be 40 characters or fewer." >&2
    exit 1
fi
hp_logo_source="${FRONT_DESK_HOME_PAGE_LOGO:-}"
if [[ -n $hp_logo_source && ! ( -f $FD_ROOT$hp_logo_source && $hp_logo_source =~ \.(svg|png|jpg|jpeg|webp)$ ) ]]; then
    echo "FRONT_DESK_HOME_PAGE_LOGO must be a picture file on this box (.svg, .png, .jpg, or .webp): $hp_logo_source" >&2
    exit 1
fi
hp_dir=/usr/local/share/front-desk/home-page
hp_nginx=/etc/nginx/conf.d/front-desk-home-page.conf
# The starting groups: another project's own file, or ours.
hp_layout="${FRONT_DESK_HOME_PAGE_GROUPS:-}"
if [[ -z $hp_layout ]]; then
    hp_layout="$here/parts/home-page/home-groups.json"
elif ! python3 -c 'import json, sys; json.load(open(sys.argv[1]))["tab_names"]' "$hp_layout" 2>/dev/null; then
    echo "FRONT_DESK_HOME_PAGE_GROUPS must be a file like parts/home-page/home-groups.json: $hp_layout" >&2
    exit 1
fi
# Calibre-Web's address, and whether it has a page for each kind (older ones don't).
hp_library="$(calibre_web_address)"
hp_kinds=0
if grep -qF 'data == "videos"' "$FD_ROOT/usr/local/calibre-web-py3/cps/web.py" 2>/dev/null; then hp_kinds=1; fi
hp_groups() {
    # What's installed, for the tiles of apps IIAB has none for.
    local have="" site
    site="$(python3 -c 'import site; print(site.getsitepackages()[0])' 2>/dev/null || true)"
    [[ -d $FD_ROOT$site/edugame_hub || -d $FD_ROOT/usr/local/lib/python3/dist-packages/edugame_hub ]] && have+=" games"
    [[ $hp_kinds -eq 1 ]] && have+=" videos"
    [[ -f $FD_ROOT/library/www/html/bentopdf/index.html ]] && have+=" pdf-tools"
    [[ -d $FD_ROOT/library/www/offline-app-store ]] && have+=" apps"
    [[ -d $FD_ROOT/library/www/nextcloud/apps/spreed || -d $FD_ROOT/library/www/nextcloud/custom_apps/spreed ]] && have+=" chat"
    [[ -f $FD_ROOT/var/lib/faya-spot/email/nextcloud-mail-added ]] && have+=" email"
    [[ -f $FD_ROOT/etc/nginx/conf.d/awstats-nginx.conf ]] && have+=" awstats"
    [[ -f $FD_ROOT/etc/nginx/conf.d/munin24-nginx.conf ]] && have+=" munin"
    local status=0
    python3 "$here/parts/home-page/home-groups.py" "$1" "${FD_ROOT:-/}" "$hp_layout" "$here/parts/home-page/icons" "$have" "$hp_library" || status=$?
    if [[ $status -eq 0 ]]; then
        FD_CHANGED=$((FD_CHANGED + 1))
    elif [[ $status -ne 3 ]]; then
        echo "The home page's groups couldn't be written." >&2
        exit 1
    fi
}

if part_on HOME_PAGE; then
    # The logo: the admin's picture, or ours.
    if [[ -n $hp_logo_source ]]; then
        hp_logo_ext="${hp_logo_source##*.}"
        hp_logo_file="$FD_ROOT$hp_logo_source"
    else
        hp_logo_ext=svg
        hp_logo_file="$here/parts/home-page/icons/front-desk-logo.svg"
    fi
    for ext in svg png jpg jpeg webp; do
        if [[ $ext != "$hp_logo_ext" ]]; then remove_file "$hp_dir/logo.$ext" || true; fi
    done
    if ! cmp -s "$hp_logo_file" "$FD_ROOT$hp_dir/logo.$hp_logo_ext"; then
        mkdir -p "$FD_ROOT$hp_dir"
        cp "$hp_logo_file" "$FD_ROOT$hp_dir/logo.$hp_logo_ext"
        chmod 644 "$FD_ROOT$hp_dir/logo.$hp_logo_ext"
        changed "wrote $hp_dir/logo.$hp_logo_ext"
    fi
    put_file "$hp_dir/home-page.css" 644 < "$here/parts/home-page/home-page.css" || true
    put_file "$hp_dir/home-page.js" 644 < <(python3 -c '
import sys
text = open(sys.argv[1]).read()
line = "  // @include tiles.js\n"
assert line in text
text = text.replace(line, open(sys.argv[2]).read(), 1)
line = "  var LIBRARY = \"/books\";"
assert line in text
sys.stdout.write(text.replace(line, "  var LIBRARY = \"%s\";" % sys.argv[3], 1))
' "$here/parts/home-page/home-page.js" "$here/shared/tiles.js" "$hp_library") || true
    # The page, with the name, the logo, and the version of its files (so browsers fetch them again
    # whenever they change).
    hp_version="$(cat "$FD_ROOT$hp_dir/home-page.css" "$FD_ROOT$hp_dir/home-page.js" | sha256sum | cut -c1-12)"
    hp_logo_version="$(sha256sum "$FD_ROOT$hp_dir/logo.$hp_logo_ext" | cut -c1-12)"
    put_file "$hp_dir/home.html" 644 < <(python3 -c '
import html, sys
text = open(sys.argv[1]).read()
for key, value in (("NAME", html.escape(sys.argv[2])), ("LOGO", sys.argv[3]), ("VERSION", sys.argv[4])):
    assert "{{" + key + "}}" in text
    text = text.replace("{{" + key + "}}", value)
sys.stdout.write(text)
' "$here/parts/home-page/home-page.html" "$hp_name" "/front-desk/home-page/logo.$hp_logo_ext?v=$hp_logo_version" "$hp_version") || true
    # The USB stick's tile shows only while a stick is plugged in: IIAB links each stick in local_content while it's
    # there, and the page asks for the list. Without this address, the page always shows the tile.
    hp_usb="
# The USB sticks plugged in now, for the home page (empty: none).
location = /front-desk/usb/ {
    alias /library/www/html/local_content/;
    index front-desk-none;
    autoindex on;
    autoindex_format json;
    add_header Cache-Control no-store;
    access_log off;
}"
    if [[ ${FRONT_DESK_HOME_PAGE_USB_ALWAYS:-no} == yes ]]; then hp_usb=""; fi
    # Short addresses for the library's pages, where nothing else on the box has them. With the library at /library,
    # /books is its Books page, and older links to /books/... still work. With it at /books, that stays its first page.
    hp_short=""
    if [[ $hp_kinds -eq 1 ]]; then
        for hp_pair in books:books videos:videos audio:audios; do
            hp_name_of="/${hp_pair%%:*}"
            if [[ $hp_name_of == "$hp_library" ]] || grep -rqsE --include='*.conf' --exclude='front-desk-*' \
                "^[[:space:]]*location[[:space:]]+[=^~*[:space:]]*$hp_name_of(/|[[:space:]]|\{)" "$FD_ROOT/etc/nginx/conf.d"; then
                continue
            fi
            hp_short+="
location = $hp_name_of { return 302 $hp_library/${hp_pair#*:}/stored; }
location = $hp_name_of/ { return 302 $hp_library/${hp_pair#*:}/stored; }"
            if [[ $hp_name_of == /books ]]; then
                hp_short+="
location ^~ /books/ { rewrite ^/books/(.*)\$ $hp_library/\$1 redirect; }"
            fi
        done
        if [[ -n $hp_short ]]; then hp_short="

# Short addresses for Calibre-Web's pages.$hp_short"; fi
    fi
    put_nginx "$hp_nginx" <<EOF
# Front Desk (github.com/togetherings-org/front-desk): written by install.sh, don't edit.
# The home page: ours at /home/, in place of IIAB's (which stays on disk).
location = /home/ {
    rewrite ^ /front-desk/home-page/home.html last;
}
location = /home/index.html {
    rewrite ^ /front-desk/home-page/home.html last;
}
location ^~ /front-desk/home-page/ {
    alias $hp_dir/;
    expires 1h;
    location = /front-desk/home-page/home.html {
        alias $hp_dir/home.html;
        default_type text/html;
        expires -1;
    }
}$hp_usb$hp_short
EOF
    nginx_apply
    # The first time, IIAB adds the apps and Kiwix sites it has that aren't in its menu yet (its own
    # menu update, which runs only while the menu's autoupdate_menu is on), so they're in a group too.
    if [[ -z $FD_ROOT && ! -d /var/lib/front-desk/home-page && -x /usr/bin/iiab-update-menus ]]; then
        /usr/bin/iiab-update-menus >/dev/null 2>&1 || echo "  IIAB's menu update didn't finish; the groups have what the menu has"
    fi
    if [[ ${FD_RESET_HOME_GROUPS:-0} -eq 1 ]]; then hp_groups reset; else hp_groups apply; fi
else
    remove_nginx "$hp_nginx"
    nginx_apply
    for file in home.html home-page.css home-page.js logo.svg logo.png logo.jpg logo.jpeg logo.webp; do
        remove_file "$hp_dir/$file" || true
    done
    rmdir "$FD_ROOT$hp_dir" 2>/dev/null || true
    if [[ -d $FD_ROOT/var/lib/front-desk/home-page ]]; then hp_groups remove; fi
fi
if [[ $FD_CHANGED -eq $hp_before ]]; then if part_on HOME_PAGE; then echo "  up to date"; else echo "  off"; fi; fi
