#!/usr/bin/env bash
# Front Desk: a home page, a menu on every page, and one sign-in for an Internet-in-a-Box (IIAB). Safe to run again
# at any time, and after every IIAB update. See README.md.
#
# Each part is on or off (settings.example.conf). This works out which ones, then runs all of them: a part that's off
# takes its changes out.
#
# Test mode: FD_ROOT=/some/folder ./install.sh writes every file under that folder instead of /, and restarts nothing.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
    echo "Usage: $0 [--settings FILE] [--reset-home-groups]"
    echo "  --settings FILE       settings to start from; the box's own (/etc/front-desk/settings.conf) win"
    echo "  --reset-home-groups   write the home page's starting groups again, even where they were changed since"
}
export FD_RESET_HOME_GROUPS # used by parts/home-page/part.sh
FD_RESET_HOME_GROUPS=0
fd_defaults=""
while [[ $# -gt 0 ]]; do
    case $1 in
        --settings)
            if [[ ! -f ${2:-} ]]; then echo "There's no settings file '${2:-}'." >&2; exit 2; fi
            fd_defaults="$2"
            shift
            ;;
        --reset-home-groups) FD_RESET_HOME_GROUPS=1 ;;
        --help | -h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
FD_ROOT="${FD_ROOT:-}"
FD_ROOT="${FD_ROOT%/}"

if [[ -z $FD_ROOT && $EUID -ne 0 ]]; then
    echo "Please run: sudo $0" >&2
    exit 1
fi
if [[ ! -f $FD_ROOT/etc/iiab/install-flags/iiab-complete ]]; then
    echo "IIAB isn't installed here, or its installer hasn't finished. Install IIAB first." >&2
    exit 1
fi

# shellcheck source=lib.sh
source "$here/lib.sh"

fd_settings="$FD_ROOT/etc/front-desk/settings.conf"
# shellcheck source=/dev/null
if [[ -n $fd_defaults ]]; then source "$fd_defaults"; fi
# shellcheck source=/dev/null
if [[ -f $fd_settings ]]; then source "$fd_settings"; fi

echo "Front Desk $(cat "$here/VERSION")${FD_ROOT:+ (test mode, in $FD_ROOT)}"

# --- Which parts are on -----------------------------------------------------------------------
# These two change how people sign in, so they start only when someone says so: in the settings, or by answering here.
fd_ask() { # NAME QUESTION
    local var="FRONT_DESK_$1" answer
    [[ -z ${!var:-} ]] || return 0
    if [[ -t 0 && -t 1 ]]; then
        read -r -p "$2 [y/N] " answer
        if [[ $answer =~ ^[Yy] ]]; then answer=yes; else answer=no; fi
        mkdir -p "$(dirname "$fd_settings")"
        printf '%s=%s\n' "$var" "$answer" >> "$fd_settings"
        printf -v "$var" %s "$answer"
    else
        echo "$var isn't set, so that part stays off (settings.example.conf)."
        printf -v "$var" no
    fi
}
if [[ -n $FD_ROOT ]] || kolibri_here; then
    fd_ask SIGN_IN "Let people sign in to the box's apps with their Kolibri accounts? Learners will need a password."
fi
if [[ -d $FD_ROOT/opt/admin/console ]]; then
    fd_ask ADMIN_PASSWORDS "Give each app's admin a password of its own, in place of the ones IIAB publishes?"
fi
FRONT_DESK_HOME_PAGE="${FRONT_DESK_HOME_PAGE:-yes}"
FRONT_DESK_MENU="${FRONT_DESK_MENU:-yes}"
FRONT_DESK_SIGN_IN="${FRONT_DESK_SIGN_IN:-no}"
FRONT_DESK_ADMIN_PASSWORDS="${FRONT_DESK_ADMIN_PASSWORDS:-no}"
for part in HOME_PAGE MENU SIGN_IN ADMIN_PASSWORDS; do
    fd_var="FRONT_DESK_$part"
    if [[ ! ${!fd_var} =~ ^(yes|no)$ ]]; then
        echo "$fd_var must be yes or no, not '${!fd_var}'." >&2
        exit 1
    fi
done
# What each part needs.
if part_on SIGN_IN && [[ -z $FD_ROOT ]] && ! kolibri_here; then
    echo "Sign in with Kolibri stays off: Kolibri isn't installed here."
    FRONT_DESK_SIGN_IN=no
fi
if part_on ADMIN_PASSWORDS && [[ ! -d $FD_ROOT/opt/admin/console ]]; then
    echo "Admin passwords stays off: IIAB's Admin Console, where admins see them, isn't installed here."
    FRONT_DESK_ADMIN_PASSWORDS=no
fi
if part_on SIGN_IN && ! part_on MENU; then
    echo "Menu is on too, since Sign in with Kolibri needs it: it signs people out of every app when they leave Kolibri."
    FRONT_DESK_MENU=yes
fi

# --- The parts -------------------------------------------------------------------------------
# In this order: Kolibri is the sign-in provider before the apps use it, the web server serves everything before
# Nextcloud reads from it, and the home page comes last, so everything else has its tile.
for fd_step in \
    parts/sign-in/passwords.sh \
    parts/sign-in/provider.sh \
    shared/kolibri-plugin/install.sh \
    parts/menu/part.sh \
    parts/admin-passwords/part.sh \
    shared/pages.sh \
    parts/sign-in/apps.sh \
    parts/home-page/part.sh; do
    # shellcheck source=/dev/null
    source "$here/$fd_step"
done

if [[ $FD_CHANGED -eq 0 ]]; then
    echo "Nothing to change: everything is up to date."
else
    echo "Done: $FD_CHANGED change(s)."
fi
