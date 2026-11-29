#!/usr/bin/env bash
# Builds the web version and puts it on Cloudflare Pages:
#   https://akarapps.pages.dev/hub/   (the root / redirects there)
#
# Needs: Flutter, python3, curl, and a Cloudflare API token with
# "Cloudflare Pages: Edit" sent as "Authorization: Bearer ..." (set
# CLOUDFLARE_API_TOKEN; in Claude's cloud session a proxy adds it).
# Uses Cloudflare's direct-upload API (manifest + files in one request).
set -euo pipefail
ACCOUNT=8945e303fc971034d53d31d475ab2532
PROJECT=akarapps
cd "$(dirname "$0")/.."

flutter build web --base-href /hub/ --no-wasm-dry-run
SITE=$(mktemp -d)
cp -r build/web "$SITE/hub"
printf '/  /hub/  302\n' > "$SITE/_redirects"

# manifest.json: "/path" -> hash; each file is sent under its hash.
ARGS=()
python3 - "$SITE" > "$SITE/files.txt" <<'PY'
import hashlib, json, os, sys
root = sys.argv[1]; manifest = {}
for dp, _, fs in os.walk(root):
    for f in fs:
        if f in ('_redirects', 'manifest.json', 'files.txt'): continue
        p = os.path.join(dp, f); rel = '/' + os.path.relpath(p, root)
        h = hashlib.sha256(open(p, 'rb').read() + rel.encode()).hexdigest()[:32]
        manifest[rel] = h; print(f'{h}={p}')
json.dump(manifest, open(os.path.join(root, 'manifest.json'), 'w'))
PY
while IFS= read -r line; do ARGS+=(-F "${line%%=*}=@${line#*=}"); done < "$SITE/files.txt"

AUTH=()
[ -n "${CLOUDFLARE_API_TOKEN:-}" ] && AUTH=(-H "Authorization: Bearer $CLOUDFLARE_API_TOKEN")
curl -sS "${AUTH[@]}" -X POST \
  "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT/pages/projects/$PROJECT/deployments" \
  -F "manifest=<$SITE/manifest.json" -F "_redirects=@$SITE/_redirects" "${ARGS[@]}" \
  | python3 -c "import json,sys; d=json.load(sys.stdin); print('ok' if d['success'] else d['errors'], (d.get('result') or {}).get('url'))"
rm -rf "$SITE"
