#!/usr/bin/env bash
# Publishes the credit lines (assets/config/credits.json) and their logos
# (assets/config/credit_logos/*) to our mirror, then checks over HTTPS that
# what is served matches byte for byte (sha256). Touches only
# public_html/mirror/credits/v1/ on the server.
#
#   tools/publish_credits.sh            # validate, upload, verify
#   tools/publish_credits.sh --check    # validate only
#
# The app picks the file up within a day (credits_service.dart); bump
# "version" when the wording changes. Logos: put <name>.png|webp|jpg in
# assets/config/credit_logos/ and set "logo": "logos/<name>.png" on the
# source (only with the owner's permission; never a hotlink).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
JSON="$ROOT/assets/config/credits.json"
LOGOS="$ROOT/assets/config/credit_logos"
KEY="$HOME/.ssh/tibyan_deploy"
HOST="root@217.76.57.212"
REMOTE="/home/ahmedhelal/web/tibyan.ahmedhelal.dev/public_html/mirror/credits/v1"
URL="https://tibyan.ahmedhelal.dev/mirror/credits/v1"
# ControlMaster sharing is unreliable on this machine.
SSH_OPTS=(-i "$KEY" -o ControlMaster=no -o ControlPath=none -o BatchMode=yes)

sha() { shasum -a 256 "$1" | cut -d' ' -f1; }

# 1. Validate: schema, no blank line, logos are mirror paths whose file exists.
python3 - "$JSON" "$LOGOS" <<'PY'
import json, os, re, sys
path, logos = sys.argv[1], sys.argv[2]
d = json.load(open(path, encoding='utf-8'))
assert isinstance(d.get('version'), int) and d['version'] >= 1, 'version'
src = d.get('sources')
assert isinstance(src, dict) and src, 'sources'
for k, e in src.items():
    for lang in ('ar', 'en'):
        for f in ('title', 'publisher', 'license', 'credit'):
            v = e[lang][f]
            assert isinstance(v, str) and v.strip(), f'{k}.{lang}.{f} is blank'
    logo = e.get('logo')
    if logo:
        assert re.fullmatch(r'logos/[a-z0-9][a-z0-9._-]*\.(png|webp|jpg)', logo), f'{k}.logo {logo}'
        assert os.path.isfile(os.path.join(logos, logo[len('logos/'):])), f'{k}: missing file for {logo}'
print(f"credits.json OK: version {d['version']}, {len(src)} sources")
PY
# The bundled Dart copy must match too (the app reads it).
python3 "$ROOT/tools/gen_credits_dart.py" >/dev/null
git -C "$ROOT" diff --quiet -- lib/features/mushaf/presentation/credits_bundled.g.dart ||
  echo "note: credits_bundled.g.dart regenerated; commit it with credits.json"

[[ "${1:-}" == "--check" ]] && exit 0

# 2. Upload (to a temporary name, then moved into place).
ssh "${SSH_OPTS[@]}" "$HOST" "mkdir -p '$REMOTE/logos'"
rsync -e "ssh ${SSH_OPTS[*]}" -t "$JSON" "$HOST:$REMOTE/credits.json.tmp"
ssh "${SSH_OPTS[@]}" "$HOST" "mv '$REMOTE/credits.json.tmp' '$REMOTE/credits.json'"
shopt -s nullglob
logo_files=("$LOGOS"/*.png "$LOGOS"/*.webp "$LOGOS"/*.jpg)
if ((${#logo_files[@]})); then
  rsync -e "ssh ${SSH_OPTS[*]}" -t "${logo_files[@]}" "$HOST:$REMOTE/logos/"
fi
ssh "${SSH_OPTS[@]}" "$HOST" "chown -R ahmedhelal:ahmedhelal '$REMOTE' && find '$REMOTE' -type f -exec chmod 644 {} + && chmod 755 '$REMOTE' '$REMOTE/logos'"

# 3. Verify over HTTPS.
fail=0
check() {
  local file="$1" url="$2" got
  got="$(curl -fsSL --max-time 20 -H 'Cache-Control: no-cache' "$url?nocache=$(date +%s)" | shasum -a 256 | cut -d' ' -f1)"
  if [[ "$got" == "$(sha "$file")" ]]; then
    echo "OK   $url  sha256 $got"
  else
    echo "FAIL $url  served $got, local $(sha "$file")"; fail=1
  fi
}
check "$JSON" "$URL/credits.json"
for f in "${logo_files[@]}"; do check "$f" "$URL/logos/$(basename "$f")"; done
exit $fail
