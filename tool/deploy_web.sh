#!/usr/bin/env bash
# Deploys the web version by hand (normally GitHub Actions does it:
# .github/workflows/deploy-web.yml). Needs CLOUDFLARE_API_TOKEN with
# "Cloudflare Pages: Edit" and Node.js for wrangler.
#   https://akarapps.pages.dev/akar-cash/   (the root / redirects there)
#   https://akarapps.pages.dev/akar-keluarga/   (AkarKeluarga only)
set -euo pipefail
cd "$(dirname "$0")/.."
flutter build web --base-href /akar-cash/ --no-wasm-dry-run
rm -rf build/site && mkdir -p build/site
cp -r build/web build/site/akar-cash
# AkarKeluarga on its own page: same app, opens that module.
cp -r build/web build/site/akar-keluarga
sed -i 's#<base href="/akar-cash/">#<base href="/akar-keluarga/">#; s#<title>[^<]*</title>#<title>AkarKeluarga</title>#; s#content="AkarCash"#content="AkarKeluarga"#' build/site/akar-keluarga/index.html
printf '/  /akar-cash/  302\n' > build/site/_redirects
CLOUDFLARE_ACCOUNT_ID=8945e303fc971034d53d31d475ab2532 \
  npx -y wrangler@4 pages deploy build/site --project-name akarapps --branch main
