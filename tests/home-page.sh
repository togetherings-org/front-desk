#!/usr/bin/env bash
# The home page at /home/, and its starting groups in IIAB's menu.
# shellcheck source=tests/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
share="$box/usr/local/share/front-desk/home-page"
defs="$www/js-menu/menu-files/menu-defs"
pictures="$www/js-menu/menu-files/images"
state="$box/var/lib/front-desk/home-page"
base=(FRONT_DESK_SIGN_IN=no FRONT_DESK_ADMIN_PASSWORDS=no)
menu() { python3 -c 'import json, sys; m = json.load(open(sys.argv[1])); print(json.dumps(eval(sys.argv[2])))' "$www/home/menu.json" "$1"; }
edit_menu() { python3 -c 'import json, sys; m = json.load(open(sys.argv[1])); exec(sys.argv[2]); json.dump(m, open(sys.argv[1], "w"), indent=2)' "$www/home/menu.json" "$1"; }
set_to "${base[@]}"
install_it > /dev/null
again
node --check "$share/home-page.js"
has "var BoxTiles" < "$share/home-page.js"
has "<title>Internet in a Box</title>" < "$share/home.html"

echo "- The groups, with their tiles' names and pictures"
[[ $(menu 'm["tab_names"]') == '["Explore", "Learn", "Library", "Collaborate", "Administration"]' ]]
[[ $(menu 'm["tab_order"]') == '[2, 3, 1, 4, 5]' ]]
[[ $(menu 'm["menu_items_2"]') == '["en-kolibri"]' ]]
[[ $(menu 'm["menu_items_3"]') == '["en-calibreweb"]' ]]
[[ $(menu 'm["menu_items_4"][0]') == '"en-usb"' ]]
[[ $(menu 'm["menu_items_5"]') == '["en-map_admin"]' ]]
for picture in "$pictures"/front-desk-*; do cmp "$picture" "$repo/parts/home-page/icons/$(basename "$picture")"; done
has '"logo_url": "front-desk-files.svg"' < "$defs/en-nextcloud.json"
has '"title": "Lessons (Kolibri)"' < "$defs/en-kolibri.json"
has '"edit_status": "local_change"' < "$defs/en-kolibri.json"
hasnt "en-oob" < "$www/home/menu.json"
hasnt "en-credits" < "$www/home/menu.json"

echo "- Kolibri's own logo, while the box has it"
has '"logo_url": "kolibri.png"' < "$defs/en-kolibri.json"
logo="$box/usr/lib/python3/dist-packages/kolibri/plugins/default_theme/static/assets/default_theme/kolibri-logo-192.png"
mkdir -p "$(dirname "$logo")"
for version in one two; do
    printf '\211PNG\377%s' "$version" > "$logo" # not text, as a real picture isn't
    install_it > /dev/null
    has '"logo_url": "front-desk-kolibri.png"' < "$defs/en-kolibri.json"
    cmp "$logo" "$pictures/front-desk-kolibri.png"
    again
done
rm -r "$box/usr/lib/python3/dist-packages/kolibri"
again
[[ -f $pictures/front-desk-kolibri.png ]]

echo "- Tiles for apps IIAB has none for, only while they're there"
mkdir -p "$www/bentopdf"
touch "$www/bentopdf/index.html"
install_it > /dev/null
has '"title": "PDF tools"' < "$defs/en-front_desk_pdf_tools.json"
[[ $(menu 'm["menu_items_4"][-1]') == '"en-front_desk_pdf_tools"' ]]
rm -r "$www/bentopdf"
install_it > /dev/null
gone /library/www/html/js-menu/menu-files/menu-defs/en-front_desk_pdf_tools.json
hasnt "pdf_tools" < "$www/home/menu.json"
again

echo "- Books and Videos open their own pages of the one library, where Calibre-Web has them"
has '"start_url": "books/books/stored"' < "$defs/en-calibreweb.json"
mkdir -p "$box/usr/local/calibre-web-py3/cps"
echo '    elif data == "videos":' > "$box/usr/local/calibre-web-py3/cps/web.py"
install_it > /dev/null
[[ $(menu 'm["menu_items_3"]') == '["en-calibreweb", "en-front_desk_videos"]' ]]
has '"start_url": "books/videos/stored"' < "$defs/en-front_desk_videos.json"
again

echo "- Short addresses for those pages, with the library at /books and at /library"
goes() { local to; to="$(get -o /dev/null -w '%{redirect_url}' "$web$1")"; [[ $to =~ ^http://box\.lan(:$port)?$2$ ]] || fail "$1 goes to '$to', not $2"; }
# shellcheck disable=SC2016 # nginx's own name
library() { printf 'location /%s/ {\n    proxy_set_header        X-Script-Name   "/%s";\n    return 200 "the library at $uri";\n}\nlocation /libros/ {\n    proxy_set_header        X-Script-Name   "/libros";\n}\n' "$1" "$1" > "$conf/calibre-web-nginx.conf"; }
library books
install_it > /dev/null
web_start
get "$web/books/" | has "the library at /books/"
goes /videos /books/videos/stored
goes /videos/ /books/videos/stored
goes /audio /books/audios/stored
web_stop
library library
install_it > /dev/null
again
has '"start_url": "library/books/stored"' < "$defs/en-calibreweb.json"
has '"start_url": "library/videos/stored"' < "$defs/en-front_desk_videos.json"
has 'var LIBRARY = "/library";' < "$share/home-page.js"
web_start
get "$web/library/" | has "the library at /library/"
goes /books /library/books/stored
goes /books/ /library/books/stored
goes /videos /library/videos/stored
goes "/books/book/12?a=b%20c" "/library/book/12\?a=b%20c"
goes /books/search/a%20b /library/search/a%20b
web_stop
printf 'location /videos/ {\n    return 200 "someone else";\n}\n' > "$conf/other.conf"
install_it > /dev/null
hasnt "/videos " < "$conf/front-desk-home-page.conf"
rm -r "$conf/other.conf" "$conf/calibre-web-nginx.conf" "$box/usr/local/calibre-web-py3"
install_it > /dev/null
hasnt "/books" < "$conf/front-desk-home-page.conf"

echo "- A Kiwix site added since"
mkdir -p "$www/common/assets" "$box/library/zims"
echo '{"test": {"file_name": "test"}, "wiktionary_en_english-only_nopic": {"file_name": "wiktionary_en_english-only_nopic_2026-11", "language": "en"}}' > "$www/common/assets/zim_version_idx.json"
echo '<library><book id="1" path="content/wiktionary_en_english-only_nopic_2026-11.zim" title="Wiktionary (English)"/></library>' > "$box/library/zims/library.xml"
install_it > /dev/null
[[ $(menu 'm["menu_items_3"]') == '["en-wiktionary_en_english-only_nopic", "en-calibreweb"]' ]]
has '"title": "Dictionary"' < "$defs/en-wiktionary_en_english-only_nopic.json"
again

echo "- Copies that IIAB adds again come out"
edit_menu 'm["menu_items_1"] += ["en-kolibri", "en-usb"]'
install_it | has "took out the copies"
again

echo "- An admin's change is theirs, until the groups are written again"
edit_menu 'm["menu_items_2"] = []'
sed -i 's/"Lessons (Kolibri)"/"Our lessons"/' "$defs/en-kolibri.json"
install_it | has "changed since"
[[ $(menu 'm["menu_items_2"]') == '[]' ]]
has '"Our lessons"' < "$defs/en-kolibri.json"
install_it --reset-home-groups > /dev/null
[[ $(menu 'm["menu_items_2"]') == '["en-kolibri"]' ]]
has '"Lessons (Kolibri)"' < "$defs/en-kolibri.json"
ls "$state"/menu-before-reset-*.json > /dev/null

echo "- Its name, logo, and groups from the settings"
cp "$repo/parts/home-page/icons/front-desk-moodle.png" "$box/logo.png"
sed 's/"Explore"/"Look around"/' "$repo/parts/home-page/home-groups.json" > "$box/groups.json"
set_to "${base[@]}" "FRONT_DESK_HOME_PAGE_NAME='Kenema <school>'" "FRONT_DESK_HOME_PAGE_LOGO=/logo.png" "FRONT_DESK_HOME_PAGE_GROUPS=$box/groups.json"
install_it > /dev/null
again
has "<title>Kenema &lt;school&gt;</title>" < "$share/home.html"
cmp "$box/logo.png" "$share/logo.png"
gone /usr/local/share/front-desk/home-page/logo.svg
[[ $(menu 'm["tab_names"][0]') == '"Look around"' ]]
for bad in "FRONT_DESK_HOME_PAGE_LOGO=/nothing.png" "FRONT_DESK_HOME_PAGE_GROUPS=/nothing.json" "FRONT_DESK_HOME_PAGE_NAME='A name that is much too long for the top of a page'"; do
    set_to "${base[@]}" "$bad"
    refused "$bad"
done
set_to "${base[@]}"
install_it > /dev/null

echo "- Served at /home/, with the menu, and the USB sticks plugged in now"
mkdir -p "$www/local_content" "$box/stick"
web_start
page="$(get "$web/home/")"
has "<title>Internet in a Box</title>" <<< "$page"
has '<script src="/front-desk/menu.js' <<< "$page"
[[ $(get -o /dev/null -w '%{content_type}' "$web/front-desk/home-page/home-page.css") == text/css ]]
sticks() { get "$web/front-desk/usb/" | python3 -c 'import json, sys; print([i["name"] for i in json.load(sys.stdin)])'; }
[[ $(sticks) == "[]" ]]
ln -s "$box/stick" "$www/local_content/USB0"
[[ $(sticks) == "['USB0']" ]]
web_stop
set_to "${base[@]}" FRONT_DESK_HOME_PAGE_USB_ALWAYS=yes
install_it > /dev/null
hasnt "/front-desk/usb/" < "$conf/front-desk-home-page.conf"

echo "- Turned off: IIAB's menu and tiles as they were"
set_to "${base[@]}" FRONT_DESK_HOME_PAGE=no
install_it > /dev/null
again
cmp "$www/home/menu.json" "$repo/tests/iiab/home/menu.json"
cmp "$defs/en-kolibri.json" "$repo/tests/iiab/home/menu-defs/en-kolibri.json"
[[ -z $(find "$pictures" -name 'front-desk-*') ]]
gone /usr/local/share/front-desk/home-page /var/lib/front-desk/home-page /etc/nginx/conf.d/front-desk-home-page.conf
