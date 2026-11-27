#!/bin/bash
# No-JS crawler check for the public site (what web-filter categorisers see).
# Usage: frontend/scripts/check-crawlable.sh [BASE_URL]   (default https://enforcement.sertantai.com)
# Public pages: <title>, meta description, >300 chars of visible text.
# Crawler files: robots/security.txt text/plain, sitemap XML. App routes: bare SPA shell (200.html).
BASE=${1:-https://enforcement.sertantai.com}; fail=0
for p in / /about /contact /docs /privacy /terms /support; do
  html=$(curl -s "$BASE$p")
  title=$(grep -o '<title>[^<]*</title>' <<<"$html" | head -1)
  desc=$(grep -c '<meta name="description"' <<<"$html")
  len=$(sed -e 's/<script[^>]*>.*<\/script>//g' <<<"$html" | tr '\n' ' ' | sed -e 's/<head>.*<\/head>//' -e 's/<[^>]*>/ /g' | tr -s ' \t' ' ' | wc -c)
  ok=OK; { [ -n "$title" ] && [ "$desc" -ge 1 ] && [ "$len" -gt 300 ]; } || { ok=FAIL; fail=1; }
  echo "$ok $p text=$len $title"
done
for p in /robots.txt /.well-known/security.txt /sitemap.xml; do
  echo "   $p $(curl -s -o /dev/null -w '%{http_code} %{content_type}' "$BASE$p")"
done
for p in /cases /dashboard /admin /auth/login; do
  b=$(curl -s "$BASE$p"); t=$(grep -c '<title>' <<<"$b")
  ok=OK; { grep -q 'kit.start\|__sveltekit' <<<"$b" && [ "$t" = 0 ]; } || { ok=FAIL; fail=1; }
  echo "$ok SPA $p $(curl -s -o /dev/null -w '%{http_code}' "$BASE$p")"
done
exit $fail
