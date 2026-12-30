#!/usr/bin/env bash
# Admin passwords: the password maker, and its page.
# shellcheck source=tests/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
set_to FRONT_DESK_SIGN_IN=no FRONT_DESK_ADMIN_PASSWORDS=yes
install_it > /dev/null
again
dir="$box/usr/local/share/front-desk/admin-passwords"
php -l "$dir/admin-passwords.php" > /dev/null
php -l "$dir/admin-passwords-mediawiki.php" > /dev/null
node --check "$dir/page.js"

echo "- Passwords of four words"
for _ in $(seq 20); do
    password="$(python3 "$dir/admin-passwords.py" make)"
    [[ $password =~ ^[a-z]+(-[a-z]+){3}$ && ${#password} -gt 15 ]] || fail "not a good password: $password"
done

echo "- Its page"
web_start
get "$web/admin/passwords/pane.html" | cmp - "$dir/pane.html"
[[ $(get -o /dev/null -w '%{http_code}' "$web/admin/passwords/") == 302 ]]
# The helper isn't running here, and nothing else answers for it.
[[ $(get -o /dev/null -w '%{http_code}' -X POST "$web/admin/passwords/list") == 502 ]]
