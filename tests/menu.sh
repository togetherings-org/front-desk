#!/usr/bin/env bash
# The menu: its script and settings, and adding scripts to the box's pages (shared/pages.sh).
# shellcheck source=tests/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
script="$box/usr/local/share/front-desk/menu.js"
pages="$conf/front-desk-pages.conf"
set_to FRONT_DESK_SIGN_IN=no FRONT_DESK_ADMIN_PASSWORDS=yes
install_it > /dev/null
node --check "$script"
has 'var LABEL = "Box Home";' < "$script"
has "var BoxTiles" < "$script"
# Its notes about who signed in stay out of local storage, which Nextcloud's sign-out clears.
hasnt "localStorage" < "$repo/parts/menu/menu.js"

echo "- On an app's page, with the number its security rules ask for"
stand_in 8085 'headers["Content-Security-Policy"] = "script-src '"'"'nonce-abc123+/='"'"'"; body = "<html><body>an app</body></html>"'
printf 'location /app/ {\n    proxy_pass http://127.0.0.1:8085;\n}\n' > "$conf/app.conf"
mkdir -p "$box/maps"
head -c 4096 /dev/urandom > "$box/maps/world.pmtiles"
echo "body { color: black; }" > "$box/maps/style.css"
printf 'location /maps/ {\n    alias /maps/;\n}\n' > "$conf/maps.conf"
web_start
page="$(get "$web/app/")"
[[ $page =~ \<script\ src=\"/front-desk/menu.js\?v=[0-9a-f]{12}\"\ nonce=\"abc123\+/=\"\ defer\>\</script\>\</body\> ]] || fail "$page"
[[ $(get -o /dev/null -w '%{http_code} %{content_type}' "$web/front-desk/menu.js") == "200 application/javascript" ]]

echo "- Not on Maps' map files, which are read by byte ranges, with their size"
head="$(get -o /dev/null -D - -H 'Range: bytes=0-15' "$web/maps/world.pmtiles" | tr -d '\r')"
has "HTTP/1.1 206" <<< "$head"
has "Content-Length: 16" <<< "$head"
has "Content-Range: bytes 0-15/4096" <<< "$head"
[[ $(get -o /dev/null -w '%{content_type}' "$web/maps/style.css") == text/css ]]

echo "- On the Admin Console, beside the Passwords tab"
console="$(get "$web/admin/index.html")"
has '<script src="js/admin_console.js"></script><script src="/admin/passwords/page.js?v=' <<< "$console"
has '<script src="/front-desk/menu.js?v=' <<< "$console"
web_stop
rm "$conf/app.conf" "$conf/maps.conf"

echo "- On Kiwix, uncompressed, with another project's script on its reader"
hasnt "/kiwix/" < "$pages"
stand_in 3000 'body = "<html><body>%s %s</body></html>" % (path, sent["Accept-Encoding"])'
printf 'location ^~ /kiwix {\n    proxy_pass http://127.0.0.1:3000;\n}\n' > "$conf/kiwix-nginx.conf"
echo "kiwix-reader /my-app/contents.js?v=1" > "$box/etc/front-desk/page-scripts/my-app"
install_it > /dev/null
again
web_start
reader="$(get -H 'Accept-Encoding: gzip' "$web/kiwix/viewer")"
has "/kiwix/viewer None" <<< "$reader"
has '/front-desk/menu.js?v=' <<< "$reader"
has '<script src="/my-app/contents.js?v=1"' <<< "$reader"
library="$(get "$web/kiwix/")"
has '/front-desk/menu.js?v=' <<< "$library"
hasnt "/my-app/" <<< "$library"
web_stop
echo "- That script still works with the menu off"
set_to FRONT_DESK_MENU=no FRONT_DESK_SIGN_IN=no FRONT_DESK_ADMIN_PASSWORDS=no
install_it > /dev/null
web_start
reader="$(get "$web/kiwix/viewer")"
has '<script src="/my-app/contents.js?v=1"' <<< "$reader"
hasnt "/front-desk/menu.js" <<< "$reader"
web_stop
set_to FRONT_DESK_SIGN_IN=no FRONT_DESK_ADMIN_PASSWORDS=no
for bad in "everywhere /a.js" "all http://example.org/a.js" "all /a.js' extra" "all"; do
    echo "$bad" > "$box/etc/front-desk/page-scripts/my-app"
    refused "a page script like \"$bad\""
done
rm "$box/etc/front-desk/page-scripts/my-app" "$conf/kiwix-nginx.conf"
install_it > /dev/null

echo "- Nextcloud's pages, built from IIAB's own section, and AWStats without frames"
cp "$repo/tests/iiab/nextcloud-nginx.conf" "$conf/nextcloud-nginx.conf"
touch "$conf/awstats-nginx.conf"
install_it > /dev/null
section="$(sed -n '/location \^~ \/nextcloud\/index.php/,$p' "$pages")"
has 'fastcgi_param HTTP_ACCEPT_ENCODING "";' <<< "$section"
has 'fastcgi_split_path_info' <<< "$section"
# shellcheck disable=SC2016 # nginx's own names
[[ $(grep -cF 'set $args framename=none&$args;' "$pages") == 4 ]]
again
rm "$conf/nextcloud-nginx.conf" "$conf/awstats-nginx.conf"
install_it > /dev/null
hasnt "nextcloud" < "$pages"
hasnt "awstats" < "$pages"

echo "- Its settings, written safely into the script, and checked"
base=(FRONT_DESK_SIGN_IN=no FRONT_DESK_ADMIN_PASSWORDS=no)
set_to "${base[@]}" "FRONT_DESK_MENU_HOME_NAME=\"Mama's <home>\"" 'FRONT_DESK_MENU_POSITIONS="moodle=left:120px books=right:5%"' 'FRONT_DESK_MENU_NAMES="home=initial"'
install_it > /dev/null
node --check "$script"
has "var LABEL = \"Mama's <home>\";" < "$script"
has 'var POSITIONS = {"books": "right:5%", "moodle": "left:120px"};' < "$script"
has 'var NAMES = {"home": "initial"};' < "$script"
for bad in 'FRONT_DESK_MENU_HOME_NAME="a|b"' 'FRONT_DESK_MENU_POSITIONS="moodle=top:5%"' 'FRONT_DESK_MENU_NAMES="moodle=full"'; do
    set_to "${base[@]}" "$bad"
    refused "$bad"
done
set_to "${base[@]}"
sed -i 's/^FQDN=.*/FQDN=kenema-school.lan/' "$box/etc/iiab/iiab.env"
install_it > /dev/null
has 'var LABEL = "Kenema School Home";' < "$script"
has 'var POSITIONS = {"bentopdf": "right:4%", "nextcloud": "right:10%"};' < "$script"
