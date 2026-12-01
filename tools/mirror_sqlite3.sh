#!/usr/bin/env bash
# Mirror the prebuilt native libraries of a sqlite3 package release onto
# https://tibyan.ahmedhelal.dev/mirror/sqlite3/sqlite3-<version>/, where the
# build hook downloads them from (pubspec.yaml hooks.user_defines.sqlite3).
#
#   tools/mirror_sqlite3.sh 3.5.2
#
# Run it BEFORE bumping sqlite3 in pubspec.lock, or every build fails with
# "Could not download". Each file is checked against the SHA-256 the package
# itself pins (lib/src/hook/asset_hashes.dart) before it is uploaded.
# Auth: SSH key (TIBYAN_DEPLOY_KEY, default ~/.ssh/tibyan_deploy).
set -euo pipefail

VERSION="${1:-}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Usage: $0 <sqlite3 version>" >&2; exit 1; }
TAG="sqlite3-$VERSION"
PKG="${PUB_CACHE:-$HOME/.pub-cache}/hosted/pub.dev/sqlite3-$VERSION"
HASHES="$PKG/lib/src/hook/asset_hashes.dart"
[ -f "$HASHES" ] || { echo "No $HASHES: run 'dart pub get' with sqlite3 $VERSION first" >&2; exit 1; }

KEY="${TIBYAN_DEPLOY_KEY:-$HOME/.ssh/tibyan_deploy}"
HOST=root@217.76.57.212
DEST=/home/ahmedhelal/web/tibyan.ahmedhelal.dev/public_html/mirror/sqlite3/$TAG

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# The plain sqlite3 builds only (not sqlite3mc, sqlcipher or the wasm files).
grep -oE "'[^']+': '[0-9a-f]{64}'" "$HASHES" | grep -vE "sqlite3mc|sqlcipher|wasm" |
  tr -d "'" | sed 's/: / /' | while read -r file hash; do
    curl -sSfL --retry 5 --retry-all-errors -o "$WORK/$file" \
      "https://github.com/simolus3/sqlite3.dart/releases/download/$TAG/$file"
    got="$(shasum -a 256 "$WORK/$file" | cut -d' ' -f1)"
    [ "$got" = "$hash" ] || { echo "Hash mismatch for $file: $got, expected $hash" >&2; exit 1; }
    echo "ok $file"
  done
(cd "$WORK" && shasum -a 256 -- *.so *.dylib *.dll > SHA256SUMS)

ssh -i "$KEY" "$HOST" "mkdir -p '$DEST'"
rsync -az -e "ssh -i $KEY" "$WORK/" "$HOST:$DEST/"
ssh -i "$KEY" "$HOST" "chown -R ahmedhelal:ahmedhelal '$(dirname "$DEST")'"
echo "Mirrored to https://tibyan.ahmedhelal.dev/mirror/sqlite3/$TAG/"
