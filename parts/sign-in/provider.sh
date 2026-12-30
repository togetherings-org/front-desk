# Sign in with Kolibri, 2 of 3: Kolibri as the box's sign-in provider (OpenID Connect). Sourced by install.sh.
# Setting: FRONT_DESK_SIGN_IN.
#
# Other programs on the box (Calibre-Web, Nextcloud, Moodle) can then offer "Sign in with Kolibri":
# people sign in on Kolibri's own page, with a password, a name only, or pictures, as their facility
# allows. This only makes Kolibri the provider; apps.sh adds each program as a client.
# - Learning Equality's provider plugin, kolibri-oidc-provider-plugin, and the library it uses,
#   django-oidc-provider, at versions we've tested, installed with pip beside the system's Python
#   packages (/usr/local). Without their dependencies: Kolibri brings its own Django, and Debian's
#   python3-jwt and python3-cryptography cover the rest. The internet is needed the first time.
# - The plugin turned on, its database tables made, and its signing key made once.
# - Until the plugin is fixed, it sends people to Kolibri's sign-in page at /user/, without IIAB's
#   /kolibri/ prefix. An nginx file of ours sends them on to /kolibri/auth/, keeping the return address.
#   It also passes on Kolibri's discovery document (/kolibri/.well-known/openid-configuration), which
#   IIAB's nginx refuses like any path with "/.", so programs can find the provider at its public address.
# Turning it off turns the plugin off, removes the packages it installed and the nginx file, and
# restarts Kolibri; Kolibri's database keeps the plugin's (empty) tables.
# shellcheck shell=bash

echo "Sign in with Kolibri, Kolibri itself:"
ksi_before=$FD_CHANGED
ksi_home=/library/kolibri
ksi_nginx=/etc/nginx/conf.d/front-desk-kolibri-sign-in.conf
ksi_installed=/var/lib/front-desk/kolibri-sign-in-packages
ksi_key_made=/var/lib/front-desk/kolibri-sign-in-key
ksi_packages="kolibri-oidc-provider-plugin==0.0.4 django-oidc-provider==0.9.0"
ksi_prefix="$(systemctl show kolibri -p Environment 2>/dev/null | grep -o 'KOLIBRI_URL_PATH_PREFIX=[^ ]*' | cut -d= -f2 || true)"
ksi_prefix="/${ksi_prefix#/}"
ksi_prefix="${ksi_prefix%/}"
[[ $ksi_prefix == / || -z $ksi_prefix ]] && ksi_prefix=/kolibri
ksi_port="$(systemctl show kolibri -p Environment 2>/dev/null | grep -o 'KOLIBRI_HTTP_PORT=[0-9]*' | cut -d= -f2 || true)"
ksi_port="${ksi_port:-8009}"
ksi_changed=0

if [[ -n $FD_ROOT ]]; then
    ksi_kolibri=1
    echo "  (test mode: Kolibri isn't here, so only our nginx file)"
elif kolibri_here; then
    ksi_kolibri=1
else
    ksi_kolibri=0
    echo "  Kolibri isn't installed here: skipped"
fi

ksi_k() { runuser -u kolibri -- env KOLIBRI_HOME="$ksi_home" kolibri "$@"; }
# ksi_version NAME: the version pip has of a package, or nothing.
ksi_version() { pip3 show "$1" 2>/dev/null | sed -n 's/^Version: //p'; }

if part_on SIGN_IN && [[ $ksi_kolibri -eq 1 ]]; then
    # nginx: send the plugin's /user/ on to Kolibri's sign-in page, with the return address.
    put_nginx "$ksi_nginx" <<EOF
# Front Desk: Kolibri's OpenID Connect provider plugin sends people to /user/, without Kolibri's
# $ksi_prefix prefix: send them on to its sign-in page, keeping the return address (parts/sign-in/provider.sh).
# Not $ksi_prefix/ itself: it would add the return address without encoding it, losing all after its first &.
location = /user/ {
    return 302 $ksi_prefix/auth/\$is_args\$args;
}

# Kolibri's OpenID Connect discovery document, which IIAB's rule against paths with /. would refuse,
# so programs can find the provider at its public address.
location = $ksi_prefix/.well-known/openid-configuration {
    proxy_set_header Host            \$http_host;
    proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
    proxy_set_header X-Scheme        \$scheme;
    proxy_set_header X-Script-Name   $ksi_prefix;
    proxy_pass http://127.0.0.1:$ksi_port;
}

# For programs on the box that send browsers to the addresses the discovery document names (Nextcloud):
# the document as the box itself reaches Kolibri, with the two browser addresses made name-free, so
# signing in works at whatever name people use, as with Calibre-Web.
location = /front-desk/kolibri-openid-configuration {
    allow 127.0.0.1;
    allow ::1;
    deny all;
    proxy_set_header Host            127.0.0.1:$ksi_port;
    proxy_set_header Accept-Encoding "";
    proxy_pass http://127.0.0.1:$ksi_port$ksi_prefix/.well-known/openid-configuration;
    sub_filter_types application/json;
    sub_filter_once off;
    sub_filter '"authorization_endpoint": "http://127.0.0.1:$ksi_port$ksi_prefix/' '"authorization_endpoint": "$ksi_prefix/';
    sub_filter '"end_session_endpoint": "http://127.0.0.1:$ksi_port$ksi_prefix/' '"end_session_endpoint": "$ksi_prefix/';
}
EOF

    if [[ -z $FD_ROOT ]]; then
        # The packages, at our versions.
        for pkg in $ksi_packages; do
            if [[ "$(ksi_version "${pkg%%==*}")" != "${pkg##*==}" ]]; then
                if pip3 install -q --break-system-packages --no-deps --no-cache-dir "$pkg" >/dev/null 2>&1; then
                    echo "  installed $pkg"
                    mkdir -p "$(dirname "$ksi_installed")"
                    grep -qx "${pkg%%==*}" "$ksi_installed" 2>/dev/null || echo "${pkg%%==*}" >> "$ksi_installed"
                    ksi_changed=1
                else
                    echo "  couldn't install $pkg (it needs the internet the first time): skipped" >&2
                fi
            fi
        done

        if [[ -n "$(ksi_version kolibri-oidc-provider-plugin)" ]]; then
            # The plugin on.
            if ! kolibri_plugin_on kolibri_oidc_provider_plugin; then
                ksi_k plugin enable kolibri_oidc_provider_plugin >/dev/null 2>&1
                echo "  turned on Kolibri's OpenID Connect provider plugin"
                ksi_changed=1
            fi
            # Its tables and its signing key, once.
            if [[ ! -f $ksi_key_made ]]; then
                ksi_k manage migrate >/dev/null 2>&1
                ksi_keys="$(ksi_k manage shell -c 'from oidc_provider.models import RSAKey; print(RSAKey.objects.count())' 2>/dev/null | tail -n 1)"
                if [[ $ksi_keys == 0 ]]; then
                    ksi_k manage creatersakey >/dev/null 2>&1
                    echo "  made its signing key"
                fi
                ksi_keys="$(ksi_k manage shell -c 'from oidc_provider.models import RSAKey; print(RSAKey.objects.count())' 2>/dev/null | tail -n 1)"
                if [[ $ksi_keys =~ ^[1-9] ]]; then
                    mkdir -p "$(dirname "$ksi_key_made")"
                    touch "$ksi_key_made"
                else
                    echo "  couldn't make the signing key: Kolibri said '$ksi_keys'" >&2
                fi
                ksi_changed=1
            fi
        fi
    fi
else
    if [[ -z $FD_ROOT && $ksi_kolibri -eq 1 ]]; then
        if kolibri_plugin_on kolibri_oidc_provider_plugin; then
            ksi_k plugin disable kolibri_oidc_provider_plugin >/dev/null 2>&1 || true
            echo "  turned off Kolibri's OpenID Connect provider plugin"
            ksi_changed=1
        fi
    fi
    if [[ -z $FD_ROOT && -f $ksi_installed ]]; then
        mapfile -t ksi_list < "$ksi_installed"
        for pkg in "${ksi_list[@]}"; do
            pip3 uninstall -q -y --break-system-packages "$pkg" >/dev/null 2>&1 && echo "  removed $pkg"
        done
        rm -f "$ksi_installed" "$ksi_key_made"
        ksi_changed=1
    fi
    remove_nginx "$ksi_nginx"
fi

nginx_apply
if [[ $ksi_changed -eq 1 && -z $FD_ROOT ]]; then restart_service kolibri; fi
if [[ $ksi_changed -eq 1 ]]; then FD_CHANGED=$((FD_CHANGED + 1)); fi
if [[ $FD_CHANGED -eq $ksi_before ]]; then echo "  up to date"; fi
