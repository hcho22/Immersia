#!/bin/sh
# Holds the product site in Web/ to what it promises: it names no maker or film (the Format Reference names stay
# internal, ADR 0015), shows no price while the price decision (DEC-02) is open, and asks nothing of any other site:
# no file loaded from another address, no script that sends or stores anything, no cookie, and the
# Content-Security-Policy in Web/public/_headers that tells the browser so. Links a reader follows are not requests.
# It also keeps a visit small: pictures below the first screen wait for the reader, and Cloudflare may compress
# the style and the script (Evidence/NativeApp/site-first-visit-142.md).
# With --deploy it also refuses a download link that would not open the app's App Store page: the page either says
# "Coming soon to the App Store" and links nowhere, or links to /app, which Web/public/_redirects sends to that page
# (Web/README.md).
#
# Usage: sh Scripts/verify-web.sh [--deploy]
set -eu
cd "$(dirname "$0")/.."
deploy=0
case "${1:-}" in
    "") ;;
    --deploy) deploy=1 ;;
    *) echo "usage: verify-web.sh [--deploy]" >&2; exit 2 ;;
esac
failed=0
fail() { printf 'verify-web: %s\n' "$1" >&2; [ -z "${2:-}" ] || printf '%s\n' "$2" >&2; failed=1; }
# The site's files, committed or not yet, so the check holds before a commit too.
files=$(git ls-files --cached --others --exclude-standard -- Web | while IFS= read -r f; do [ -f "$f" ] && printf '%s\n' "$f"; done)
[ -n "$files" ] || { echo "verify-web: Web/ has no files" >&2; exit 1; }
search() { printf '%s\n' "$files" | tr '\n' '\0' | xargs -0 grep -nIiE "$@" -- 2>/dev/null || true; }
page_files=$(printf '%s\n' "$files" | grep -E '\.(html|css|js|mjs|svg)$' || true)
search_pages() { [ -z "$page_files" ] || printf '%s\n' "$page_files" | tr '\n' '\0' | xargs -0 grep -nIiE "$@" -- 2>/dev/null || true; }

# Every Format Reference name in the domain's Relationships (CONTEXT.md), as the app's own copy test lists them.
makers='\b(Kodak|Polaroid|Hasselblad|Bolex|Fun ?Saver|Portra|Tri-?X|Kodachrome|Instamatic|Vision ?3|Double-?X|Eastman|500C|H16)\b'
found=$(search "$makers")
[ -z "$found" ] || fail "the site names a maker or a film, which stay internal:" "$found"

found=$(search '([$€£¥][[:space:]]?[0-9])|([0-9][.,]?[0-9]*[[:space:]]?(USD|EUR|GBP))|\bper (month|year|week)\b|/(mo|month|yr|year)\b')
[ -z "$found" ] || fail "the site shows a price, which waits for the price decision:" "$found"

# Anything the browser would fetch from another address: an element's src, srcset or poster, a stylesheet, icon,
# preload or manifest link, a CSS url() or @import, a frame or a form's action.
remote='(\b(src|srcset|poster|action|data)[[:space:]]*=[[:space:]]*["'"'"']?[[:space:]]*(https?:)?//)|(<link[^>]*href[[:space:]]*=[[:space:]]*["'"'"']?(https?:)?//)|(url\([[:space:]]*["'"'"']?(https?:)?//)|@import|<(iframe|embed|object)\b'
found=$(search_pages "$remote")
[ -z "$found" ] || fail "the site loads something from another address:" "$found"

# Script that sends or keeps anything about the reader.
found=$(search_pages '\b(fetch|XMLHttpRequest|sendBeacon|WebSocket|EventSource|importScripts)\b|import\(|document\.cookie|localStorage|sessionStorage|indexedDB|serviceWorker')
[ -z "$found" ] || fail "the site's script sends or stores something:" "$found"

headers=Web/public/_headers
if [ ! -f "$headers" ] || ! grep -q "Content-Security-Policy: default-src 'none';" "$headers"; then
    fail "$headers must send a Content-Security-Policy starting default-src 'none', so the browser loads nothing from elsewhere"
elif grep -E '^[[:space:]]*Content-Security-Policy:' "$headers" | grep -qE 'https?:|\*|unsafe-'; then
    fail "$headers lets the page load from another address or run inline code:" "$(grep -n 'Content-Security-Policy' "$headers")"
fi
# The rule for every address, up to the next one: without no-transform Cloudflare may add its analytics script there.
if ! sed -n '/^\/\*[[:space:]]*$/,/^\/[^*]/p' "$headers" 2>/dev/null | grep -qiE '^[[:space:]]+Cache-Control:.*\bno-transform\b'; then
    fail "$headers must send Cache-Control: no-transform for /*, so Cloudflare adds no analytics script to the page"
fi
# The style and the script take that rule's Cache-Control too, joined to their own, unless their rule removes it first.
for file in /styles.css /main.js; do
    awk -v file="$file" '
        /^\// { mine = ($1 == file) }
        mine && $1 == "!" && tolower($2) == "cache-control" { removed = 1 }
        mine && tolower($1) == "cache-control:" { own = removed && tolower($0) !~ /no-transform/ }
        END { exit !own }' "$headers" 2>/dev/null ||
        fail "$headers must remove Cache-Control for $file and set it again without no-transform, or Cloudflare sends it uncompressed"
done
# The first screen's own picture is a background in styles.css, so every introduction picture in an <img> is below it.
# The 16mm's in color loads at once all the same: the scroll story shows it too, and Safari's engine can send a picture
# again on later visits when one use of it is lazy and another is not.
found=$(search_pages -o '<img\b[^>]*/pictures/introduction-[^>]*>' | awk '
    { lazy = tolower($0) ~ /[ \t]loading[ \t]*=[ \t]*["'"'"']?lazy/; story = /introduction-16mm-color\./ }
    lazy == story')
[ -z "$found" ] || fail "a picture below the first screen needs loading=\"lazy\", all but the 16mm's in color, which must not have it:" "$found"
# A <script> without src= holds its code inline, whether or not that code starts on the tag's line.
found=$(search_pages '<style\b|[[:space:]]style[[:space:]]*=|[[:space:]]on[a-z]+[[:space:]]*='; search_pages '<script\b' | grep -viE '<script\b[^>]*[[:space:]]src[[:space:]]*=' || true)
[ -z "$found" ] || fail "the site has inline script, style or handlers, which its Content-Security-Policy blocks:" "$found"

if [ "$deploy" = 1 ]; then
    redirects=Web/public/_redirects
    links=$(search_pages 'href[[:space:]]*=[[:space:]]*["'"'"']?(/app["'"'"'[:space:]>?#]|https?://apps\.apple\.com)')
    soon=$(search_pages 'coming soon to the app store')
    rules=$([ ! -f "$redirects" ] || grep -vE '^[[:space:]]*(#|$)' "$redirects" || true)
    if [ -n "$links" ] && [ -n "$soon" ]; then
        fail "the site both links to the App Store and says it is coming soon; keep one:" "$links
$soon"
    elif [ -n "$links" ]; then
        printf '%s\n' "$rules" | grep -qE '^/app[[:space:]]+https://apps\.apple\.com/([a-z]{2}/)?app/([a-z0-9-]+/)?id[0-9]+[[:space:]]+30[12]' ||
            fail "$redirects must send /app to the app's App Store page, https://apps.apple.com/app/id<digits>, since the site links to it:" "$links"
    elif [ -z "$soon" ]; then
        fail "the site neither links to the App Store nor says Coming soon to the App Store"
    elif printf '%s\n' "$rules" | grep -q 'apps\.apple\.com'; then
        fail "$redirects sends readers to an App Store page while the site says it is coming soon"
    fi
fi
exit "$failed"
