#!/bin/sh
# Makes Web/dist, the copy of Web/public that Cloudflare serves, with the support address on the support page, the
# privacy policy and the terms. The repository holds {{SUPPORT_ADDRESS}} in its place, since the address stays out of
# it (Backend/SETUP.md, 5a).
# The address is the one the app shows, IMMERSIA_SUPPORT_ADDRESS in App/Immersia/Config/Server.local.xcconfig, so a page
# never goes out without an address or with another one.
#
# Usage: sh Scripts/build-web.sh
set -eu
cd "$(dirname "$0")/.."
config=App/Immersia/Config/Server.local.xcconfig
address=$([ ! -f "$config" ] || sed -n 's/^IMMERSIA_SUPPORT_ADDRESS[[:space:]]*=[[:space:]]*//p' "$config" | tail -n 1)
case "$address" in
    *example.com*) address="" ;;
esac
printf '%s\n' "$address" | grep -qE '^[A-Za-z0-9._+-]+@[A-Za-z0-9.-]+\.[A-Za-z]+$' || {
    echo "build-web: set IMMERSIA_SUPPORT_ADDRESS in $config to the address that receives support's mail" >&2
    exit 1
}
sh Scripts/verify-web.sh --deploy
rm -rf Web/dist
cp -R Web/public Web/dist
for page in Web/public/*.html; do
    sed "s/{{SUPPORT_ADDRESS}}/$address/g" "$page" > "Web/dist/${page##*/}"
done
echo "build-web: Web/dist is ready, with $address on the support page, the privacy policy and the terms"
