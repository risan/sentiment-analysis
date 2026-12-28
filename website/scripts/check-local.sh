#!/usr/bin/env bash
# Builds the site and serves it with astro preview,
# then checks the pages that matter. Run from website/ with: npm run check:local
set -euo pipefail

port=8787
base="http://localhost:${port}"
body="$(mktemp)"
log="$(mktemp)"

if curl -s -m 2 -o /dev/null "$base/"; then
  echo "FAIL something already answers on port ${port}; stop it first so the checks hit this build"
  exit 1
fi

npm run build

node_modules/.bin/astro preview --port "$port" --ignore-lock >"$log" 2>&1 &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true; rm -f "$body" "$log"' EXIT

ready=false

for _ in $(seq 1 60); do
  if ! kill -0 "$server_pid" 2>/dev/null; then
    echo "FAIL astro preview exited before it was ready; its log:"
    cat "$log"
    exit 1
  fi

  if curl -s -m 2 -o /dev/null "$base/"; then
    ready=true
    break
  fi

  sleep 1
done

if [ "$ready" = false ]; then
  echo "FAIL astro preview did not answer on port ${port} within 60 seconds; its log:"
  cat "$log"
  exit 1
fi

failures=0

# astro preview does not read the Cloudflare settings, so the package shows if Cloudflare will serve the 404 page.
npm run cf:deploy -- --dry-run

if grep -q '"notFoundHandling":"404-page"' .cloudflare/output/v1/workers/default/worker.config.json; then
  echo "ok   Cloudflare serves the site's 404 page"
else
  echo "FAIL cloudflare.config.ts does not set the 404 page"
  failures=$((failures + 1))
fi

check() {
  local path="$1" expected="$2" code
  code="$(curl -sS -m 10 -o "$body" -w '%{http_code}' "$base$path")"

  if [ "$code" = "$expected" ]; then
    echo "ok   GET $path -> $code"
  else
    echo "FAIL GET $path -> $code (expected $expected)"
    failures=$((failures + 1))
  fi
}

check / 200
check /reference/analyzer/ 200
check /guides/languages/ 200
check /sitemap-index.xml 200
check /robots.txt 200

# The marker proves that the build has the site's own 404 page, not the homepage.
check /no-such-page/ 404

if grep -q 'scored 0.0000 because it does not exist' "$body"; then
  echo "ok   404 body has the site's 404 marker"
else
  echo "FAIL 404 body is missing the site's 404 marker"
  failures=$((failures + 1))
fi

exit "$failures"
