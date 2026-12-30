# Our scripts on the box's pages, all in one place. Sourced by install.sh.
#
# Each script has a file of its own in /etc/front-desk/page-scripts, with one line: which pages it goes on, then its
# address. The pages are:
# - all: every page on the box
# - kiwix-reader: the page that Kiwix shows articles in
# - admin-console: IIAB's Admin Console (after the console's own script)
# This step makes the web server's settings from those files. Another project can add its script with a file there, and
# run install.sh again: nginx takes only one section for an address, so two projects can't each write their own.
#
# How it works: IIAB sends every app through one nginx server, and loads our nginx files inside it. nginx can only add to
# pages that it gets uncompressed. Every app sends them that way except Kiwix and Nextcloud, so our file asks those two for
# their pages uncompressed. Kiwix's articles are in a frame inside its reader, so IIAB's own section still serves them.
# Apps with strict security rules (Nextcloud) only run scripts with the number ("nonce") that their rules name for that
# page, and nginx copies it from the rules onto ours.
# shellcheck shell=bash disable=SC2154 # $here is install.sh's folder

echo "Our scripts on the box's pages:"
pg_before=$FD_CHANGED
pg_scripts=/etc/front-desk/page-scripts
pg_nginx=/etc/nginx/conf.d/front-desk-pages.conf
pg_nonce=/etc/nginx/sites-enabled/front-desk-nonce.conf

# pg_tags PAGES: the tags of the scripts for these pages, by their files' names.
pg_tags() {
    local file pages address rest
    for file in "$FD_ROOT$pg_scripts"/*; do
        [[ -f $file ]] || continue
        read -r pages address rest < "$file" || true
        if [[ ! $pages =~ ^(all|kiwix-reader|admin-console)$ || ! $address =~ ^/[A-Za-z0-9/_.?=\&-]+$ || -n $rest ]]; then
            echo "$pg_scripts/$(basename "$file") isn't like: all /my-app/script.js" >&2
            exit 1
        fi
        # The Admin Console's scripts run straight away, as the console's own do; the others wait for the page.
        [[ $pages == "$1" ]] || continue
        if [[ $pages == admin-console ]]; then
            printf '<script src="%s"></script>' "$address"
        else
            # shellcheck disable=SC2016 # nginx fills in the nonce
            printf '<script src="%s" nonce="$front_desk_nonce" defer></script>' "$address"
        fi
    done
}
pg_all="$(pg_tags all)"
pg_reader="$(pg_tags kiwix-reader)"
pg_console="$(pg_tags admin-console)"

if [[ -z $pg_all$pg_reader$pg_console ]]; then
    remove_nginx "$pg_nginx"
    remove_nginx "$pg_nonce"
else
    # pg_filter TAGS: the line that puts them at the end of a page.
    pg_filter() { printf "sub_filter '</body>' '%s</body>';" "$1"; }
    pg_everywhere=""
    if [[ -n $pg_all ]]; then
        pg_everywhere="
$(pg_filter "$pg_all")
sub_filter_once on;"
    fi
    pg_sections=""

    # Kiwix, at its address in IIAB's Kiwix section (none if it isn't installed).
    pg_kiwix="$(sed -n 's|^[[:space:]]*proxy_pass \(http://127\.0\.0\.1:[0-9]*\);.*|\1|p' \
        "$FD_ROOT/etc/nginx/conf.d/kiwix-nginx.conf" 2>/dev/null | head -n 1 || true)"
    pg_kiwix_pages=""
    if [[ -n $pg_kiwix && -n $pg_all ]]; then pg_kiwix_pages="/kiwix/"; fi
    if [[ -n $pg_kiwix && -n $pg_all$pg_reader ]]; then pg_kiwix_pages+=" /kiwix/viewer"; fi
    for page in $pg_kiwix_pages; do
        pg_own=""
        if [[ $page == /kiwix/viewer && -n $pg_reader ]]; then
            pg_own="
    $(pg_filter "$pg_all$pg_reader")"
        fi
        pg_sections+="
# Kiwix's $page, uncompressed.
location = $page {
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header Host      \$http_host;
    proxy_set_header Accept-Encoding \"\";
    # Always the whole page: a browser's copy from before our script would otherwise come back as
    # \"not modified\" and stay without it.
    proxy_set_header If-None-Match \"\";
    proxy_set_header If-Modified-Since \"\";
    proxy_hide_header ETag;
    proxy_http_version 1.1;
    proxy_set_header Connection \"\";
    proxy_pass $pg_kiwix;$pg_own
}
"
    done

    if [[ -n $pg_all ]]; then
        # Nextcloud's pages, uncompressed: built from IIAB's own section (nothing if Nextcloud isn't here).
        pg_sections+="
$(python3 "$here/shared/nextcloud-pages-nginx.py" "$FD_ROOT/etc/nginx/conf.d/nextcloud-nginx.conf")"
        # AWStats opens as two frames, where a page has no place for the menu. It has a view without frames, so ours asks
        # for that one unless a link names another.
        if [[ -e $FD_ROOT/etc/nginx/conf.d/awstats-nginx.conf ]]; then
            for page in /awstats /awstats/ /awstats.pl /awstats/awstats.pl; do
                pg_sections+="
location = $page {
    if (\$arg_framename ~ \"^(index)?\$\") {
        set \$args framename=none&\$args;
    }
    rewrite ^ /cgi-bin/awstats.pl last;
}
"
            done
        fi
    fi

    if [[ -n $pg_console && -d $FD_ROOT/opt/admin/console ]]; then
        # A section with lines of its own doesn't take the shared one, so this has both.
        pg_own=""
        if [[ -n $pg_all ]]; then
            pg_own="
    $(pg_filter "$pg_all")"
        fi
        pg_sections+="
# IIAB's Admin Console.
location = /admin/index.html {
    alias /opt/admin/console/index.html;
    add_header X-Frame-Options \"SAMEORIGIN\" always;
    sub_filter '<script src=\"js/admin_console.js\"></script>' '<script src=\"js/admin_console.js\"></script>$pg_console';$pg_own
    sub_filter_once on;
}
"
    fi

    # The nonce comes from a map, which belongs outside servers: nginx's main settings read
    # sites-enabled there, while conf.d is read inside IIAB's server.
    put_nginx "$pg_nonce" <<'EOF'
# Front Desk (github.com/togetherings-org/front-desk): written by install.sh, don't edit.
# The nonce in a page's security rules, for our scripts' tags.
map $sent_http_content_security_policy $front_desk_nonce {
    default "";
    "~nonce-(?<front_desk_n>[A-Za-z0-9+/=_-]+)" $front_desk_n;
}

# Our scripts are added only to pages (text/html), and nginx calls a file of a type it doesn't know
# a page. Maps' map files (.pmtiles) are one: treated as pages, they lose the byte ranges and
# size the map needs, and the map stays blank. Naming their type keeps them out.
types {
    application/vnd.pmtiles pmtiles;
}
EOF
    put_nginx "$pg_nginx" <<EOF
# Front Desk (github.com/togetherings-org/front-desk): written by install.sh, don't edit.
# Our scripts on the box's pages, from $pg_scripts (shared/pages.sh).$pg_everywhere
$pg_sections
EOF
fi
nginx_apply
if [[ $FD_CHANGED -eq $pg_before ]]; then echo "  up to date"; fi
