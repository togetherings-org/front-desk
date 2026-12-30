#!/usr/bin/env bash
# Runs every test, or the ones named: tests/run.sh menu home-page
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
if [[ $# -eq 0 ]]; then set -- parts menu home-page sign-in admin-passwords browser; fi
for name in "$@"; do
    echo "== $name"
    "./$name.sh"
done
echo "All passed."
