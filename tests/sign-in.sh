#!/usr/bin/env bash
# Sign in with Kolibri: our web server file, with a stand-in for Kolibri, and the parts that run inside other programs.
# shellcheck source=tests/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
set_to FRONT_DESK_SIGN_IN=yes FRONT_DESK_ADMIN_PASSWORDS=no
install_it > /dev/null
again
stand_in 8009 'base = "http://%s/kolibri" % host
status = 200 if path == "/kolibri/.well-known/openid-configuration" else 404
headers = {"Content-Type": "application/json"}
body = json.dumps({"issuer": base, "authorization_endpoint": base + "/oidc_provider/authorize", "end_session_endpoint": base + "/oidc_provider/end-session", "token_endpoint": base + "/oidc_provider/token"})'
web_start

echo "- The provider's sign-in address goes on to Kolibri's sign-in page, with the return address whole"
user="$(get -o /dev/null -w '%{http_code} %{redirect_url}' "$web/user/?next=/a%26b")"
[[ $user =~ ^302\ http://box\.lan(:$port)?/kolibri/auth/\?next=/a%26b$ ]] || fail "$user"

echo "- The discovery document at the public address, past IIAB's rule against paths with /."
get "$web/kolibri/.well-known/openid-configuration" | has '"issuer": "http://box.lan/kolibri"'

echo "- The box's own copy: as the box reaches Kolibri, with the browser addresses made name-free"
copy="$(get "$web/front-desk/kolibri-openid-configuration")"
has '"issuer": "http://127.0.0.1:8009/kolibri"' <<< "$copy"
has '"authorization_endpoint": "/kolibri/oidc_provider/authorize"' <<< "$copy"
has '"end_session_endpoint": "/kolibri/oidc_provider/end-session"' <<< "$copy"
has '"token_endpoint": "http://127.0.0.1:8009/kolibri/oidc_provider/token"' <<< "$copy"

echo "- The Python inside the scripts compiles"
python3 - "$repo"/parts/*/*.sh <<'EOF'
import re, sys
found = 0
for path in sys.argv[1:]:
    for code in re.findall(r"<<'PY'[^\n]*\n(.*?)\nPY\n", open(path, encoding="utf-8").read(), re.S):
        compile(code, path, "exec")
        found += 1
assert found >= 4, found
EOF
