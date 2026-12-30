#!/usr/bin/env bash
# The home page and the menu in a real browser, with stand-ins for Kolibri and Calibre-Web (tests/browser.py).
# shellcheck source=tests/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
mkdir -p "$box/usr/local/calibre-web-py3/cps"
echo '    elif data == "videos":' > "$box/usr/local/calibre-web-py3/cps/web.py" # Calibre-Web has pages by kind
set_to FRONT_DESK_SIGN_IN=yes FRONT_DESK_ADMIN_PASSWORDS=no 'FRONT_DESK_HOME_PAGE_NAME="Test library"'
install_it > /dev/null
# Test mode has no apps to sign in to, so the list for the menu is written here, as parts/sign-in/apps.sh would.
echo '[{"path": "books", "name": "Books", "kind": "calibre-web", "signIn": "/books/login/oidc"}]' > "$box/usr/local/share/front-desk/sign-in-with-kolibri.json"
printf 'location = /front-desk/sign-in-with-kolibri.json {\n    alias /usr/local/share/front-desk/sign-in-with-kolibri.json;\n}\n' > "$conf/apps.conf"
printf 'location /kolibri/ {\n    proxy_pass http://127.0.0.1:8009;\n}\nlocation /books/ {\n    proxy_pass http://127.0.0.1:8083;\n}\n' > "$conf/stand-ins.conf"
mkdir -p "$www/local_content"
web_start
python3 "$repo/tests/browser.py" "$port"
