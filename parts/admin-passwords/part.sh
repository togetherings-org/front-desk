# The apps' own admin passwords, and a page that lists them. Sourced by install.sh. Setting: FRONT_DESK_ADMIN_PASSWORDS.
#
# IIAB gives each app one admin account, with a password it publishes in its own documentation, and
# leaves Gitea's and JupyterHub's admin to whoever comes first. The first time this sees an app,
# it gives that account a random password of four words (admin-passwords.py), unless someone
# already chose another one. After that the installer never changes it again. The passwords are in
# /etc/front-desk/admin-passwords.json, which only root can read.
#
# The page is a tab in the Admin Console, which uses the console's own sign-in. IIAB's files stay as they
# are: shared/pages.sh adds the tab's script as the console is sent. /admin/passwords/ leads there.
# Munin isn't listed: IIAB makes it a password too, but nothing asks for it.
# An admin can also reset an app's password there, for example one that was changed in the app and that the
# box doesn't know. The page's password generator changes nothing.
# The Admin Console's own account (such as pi) isn't changed; the page warns if its password is a published one.
# Turning it off takes the page out. The apps keep their passwords, and so does the file.
# shellcheck shell=bash disable=SC2154 # $here is install.sh's folder

echo "Admin passwords:"
adp_before=$FD_CHANGED
adp_dir=/usr/local/share/front-desk/admin-passwords
adp_unit=/etc/systemd/system/front-desk-admin-passwords.service
adp_nginx=/etc/nginx/conf.d/front-desk-admin-passwords.conf
adp_page=/etc/front-desk/page-scripts/admin-passwords
adp_port=8921

if part_on ADMIN_PASSWORDS; then
    adp_service=0
    if put_file "$adp_dir/admin-passwords.py" 755 < "$here/parts/admin-passwords/admin-passwords.py"; then adp_service=1; fi
    for file in admin-passwords.php admin-passwords-mediawiki.php passphrase-words.txt; do
        put_file "$adp_dir/$file" 644 < "$here/parts/admin-passwords/$file" || true
    done
    adp_version="$(cat "$here/parts/admin-passwords/admin-passwords.js" | sha256sum | cut -c1-12)"
    put_file "$adp_dir/page.js" 644 < "$here/parts/admin-passwords/admin-passwords.js" || true
    put_file "$adp_dir/pane.html" 644 < "$here/parts/admin-passwords/admin-passwords.html" || true

    if put_file "$adp_unit" 644 <<EOF; then adp_service=1; reload_systemd; fi
# Front Desk (github.com/togetherings-org/front-desk): written by install.sh, don't edit.
# The Passwords page's helper (parts/admin-passwords). Only the web server on this box reaches it.
[Unit]
Description=Front Desk: the Passwords page
After=network.target

[Service]
Environment=FRONT_DESK_ADMIN_PASSWORDS_PORT=$adp_port
ExecStart=/usr/bin/python3 $adp_dir/admin-passwords.py serve
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

    put_nginx "$adp_nginx" <<EOF
# Front Desk (github.com/togetherings-org/front-desk): written by install.sh, don't edit.
# The Admin Console's Passwords tab.
location = /admin/passwords {
    return 302 /admin/#Passwords;
}
location ^~ /admin/passwords/ {
    return 302 /admin/#Passwords;
}
location = /admin/passwords/page.js {
    alias $adp_dir/page.js;
    default_type application/javascript;
}
location = /admin/passwords/pane.html {
    alias $adp_dir/pane.html;
    add_header Cache-Control "no-store" always;
}
location = /admin/passwords/words.txt {
    alias $adp_dir/passphrase-words.txt;
}
location = /admin/passwords/list {
    client_max_body_size 1k;
    proxy_set_header Host \$http_host;
    proxy_read_timeout 300s;
    proxy_pass http://127.0.0.1:$adp_port;
}
location = /admin/passwords/reset {
    client_max_body_size 1k;
    proxy_set_header Host \$http_host;
    proxy_read_timeout 300s;
    proxy_pass http://127.0.0.1:$adp_port;
}
EOF
    # Its tab, added to the Admin Console by shared/pages.sh.
    put_file "$adp_page" 644 <<< "admin-console /admin/passwords/page.js?v=$adp_version" || true

    if [[ -z $FD_ROOT ]]; then
        adp_out="$(python3 "$adp_dir/admin-passwords.py" setup)"
        if [[ -n $adp_out ]]; then
            while read -r line; do echo "  $line"; done <<< "$adp_out"
            if grep -qv "the next run tries again" <<< "$adp_out"; then
                FD_CHANGED=$((FD_CHANGED + $(grep -cv "the next run tries again" <<< "$adp_out")))
                # Printed for the person setting up the box, but never into a log or another program.
                if [[ -t 1 ]]; then
                    echo "  Write these down, or see them later on the Passwords page in the Admin Console:"
                    python3 "$adp_dir/admin-passwords.py" show
                else
                    echo "  See them on the Passwords page in the Admin Console"
                fi
            fi
        fi
        if ! systemctl is-enabled -q front-desk-admin-passwords 2>/dev/null; then
            systemctl enable -q front-desk-admin-passwords
        fi
        if [[ $adp_service -eq 1 ]] || ! systemctl is-active -q front-desk-admin-passwords; then
            restart_service front-desk-admin-passwords
        fi
    fi
else
    if [[ -z $FD_ROOT ]] && systemctl is-enabled -q front-desk-admin-passwords 2>/dev/null; then
        systemctl disable -q --now front-desk-admin-passwords
    fi
    if remove_file "$adp_unit"; then reload_systemd; fi
    remove_nginx "$adp_nginx"
    remove_file "$adp_page" || true
    for file in admin-passwords.py admin-passwords.php admin-passwords-mediawiki.php passphrase-words.txt page.js pane.html; do
        remove_file "$adp_dir/$file" || true
    done
    if [[ -d $FD_ROOT$adp_dir ]]; then rm -rf "$FD_ROOT$adp_dir/__pycache__"; rmdir "$FD_ROOT$adp_dir" 2>/dev/null || true; fi
fi
if [[ $FD_CHANGED -eq $adp_before ]]; then if part_on ADMIN_PASSWORDS; then echo "  up to date"; else echo "  off"; fi; fi
