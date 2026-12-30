#!/usr/bin/env bash
# Makes the release's files in dist/: front-desk-<version>.tar.gz, with only what a box needs, and SHA256SUMS.
# The same files every time from the same commit.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
version="$(cat VERSION)"
rm -rf dist
mkdir dist
git archive --format=tar --prefix="front-desk-$version/" HEAD \
    install.sh lib.sh VERSION LICENSE README.md CHANGELOG.md settings.example.conf parts shared docs | gzip -9n > "dist/front-desk-$version.tar.gz"
(cd dist && sha256sum -- *.tar.gz > SHA256SUMS && cat SHA256SUMS)
