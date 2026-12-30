#!/usr/bin/env bash
# Which parts are on, what each needs, and taking everything out.
# shellcheck source=tests/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
cp -R "$www" "$box/before"

echo "- With no settings: Home page and Menu, and it doesn't turn on the two that change how people sign in"
install_it < /dev/null | has "FRONT_DESK_SIGN_IN isn't set"
there /usr/local/share/front-desk/menu.js /usr/local/share/front-desk/home-page/home.html
gone /usr/local/share/front-desk/admin-passwords /etc/nginx/conf.d/front-desk-kolibri-sign-in.conf
again

echo "- Each part alone"
none=(FRONT_DESK_HOME_PAGE=no FRONT_DESK_MENU=no FRONT_DESK_SIGN_IN=no FRONT_DESK_ADMIN_PASSWORDS=no)
declare -A made=(
    [HOME_PAGE]=/etc/nginx/conf.d/front-desk-home-page.conf
    [MENU]=/etc/nginx/conf.d/front-desk-menu.conf
    [ADMIN_PASSWORDS]=/etc/nginx/conf.d/front-desk-admin-passwords.conf
)
for part in "${!made[@]}"; do
    set_to "${none[@]}" "FRONT_DESK_$part=yes"
    install_it > /dev/null
    again
    for other in "${!made[@]}"; do
        if [[ $other == "$part" ]]; then there "${made[$other]}"; else gone "${made[$other]}"; fi
    done
    web_start
    web_stop
done

echo "- Sign in with Kolibri turns on Menu, and says so"
set_to "${none[@]}" FRONT_DESK_SIGN_IN=yes
install_it | has "Menu is on too, since Sign in with Kolibri needs it"
there /etc/nginx/conf.d/front-desk-kolibri-sign-in.conf "${made[MENU]}"
again

echo "- Admin passwords needs the Admin Console"
mv "$box/opt/admin" "$box/opt/no-admin"
set_to "${none[@]}" FRONT_DESK_ADMIN_PASSWORDS=yes
install_it | has "Admin passwords stays off"
gone "${made[ADMIN_PASSWORDS]}"
mv "$box/opt/no-admin" "$box/opt/admin"

echo "- Settings from another project, and the box's own on top"
printf 'FRONT_DESK_HOME_PAGE_NAME="From the project"\nFRONT_DESK_MENU=no\n' > "$box/project.conf"
set_to FRONT_DESK_MENU=yes
install_it --settings "$box/project.conf" > /dev/null
has "<title>From the project</title>" < "$box/usr/local/share/front-desk/home-page/home.html"
there "${made[MENU]}"
set_to FRONT_DESK_MENU=maybe
refused "a part that's neither yes nor no"
if install_it --nonsense 2> /dev/null; then fail "an unknown option should stop the installer"; fi

echo "- Everything on, then everything off: the box is as it was"
set_to FRONT_DESK_HOME_PAGE=yes FRONT_DESK_MENU=yes FRONT_DESK_SIGN_IN=yes FRONT_DESK_ADMIN_PASSWORDS=yes
install_it > /dev/null
again
set_to "${none[@]}"
install_it > /dev/null
again
diff -r "$box/before" "$www"
left="$(find "$box/etc" "$box/usr" "$box/var" "$box/library" -type f -name '*front*desk*' ! -path "$box/before/*" 2>/dev/null; find "$box/usr/local/share/front-desk" "$box/etc/front-desk/page-scripts" "$box/var/lib/front-desk" -type f 2>/dev/null || true)"
[[ -z $left ]] || fail "left behind: $left"
