#!/bin/sh
# Fails a build whose server settings would quietly give the wrong app. Xcode exports the build settings it reads here.
set -eu

# The product's earlier name (the rename PRD, RN-13): these keys reach no code now, so the app would have no server.
retired=$(env | sed -n 's/^\(IMMERSE_[A-Z0-9_]*\)=.*/\1/p' | sort | tr '\n' ' ')
[ -z "$retired" ] || { echo "error: Config/Server.local.xcconfig or Server.public.xcconfig sets retired keys: ${retired}- rename them IMMERSIA_*."; exit 1; }

# Only the public services may be in a Release build, which is what App Store Connect gets (Backend/SETUP.md, step 11).
[ "${CONFIGURATION:-}" = Release ] || exit 0
refuse() { echo "error: Config/Server.public.xcconfig $1 (Backend/SETUP.md, step 11)."; exit 1; }

case "${IMMERSIA_CLERK_PUBLISHABLE_KEY:-}" in
    ''|pk_live_*) ;;
    *) refuse "names a Clerk key that is not a production instance's, pk_live_..." ;;
esac
development="$(dirname "$0")/Server.local.xcconfig"
if [ -f "$development" ]; then
    for key in IMMERSIA_CONVEX_URL IMMERSIA_JOIN_HOST; do
        eval "value=\${$key:-}"
        # xcconfig writes a URL's "//" as "/$()/" and keeps the last line that sets a key.
        other=$(sed -n "s/^[[:space:]]*$key[[:space:]]*=[[:space:]]*//p" "$development" | tail -n 1 | sed -e 's/\$()//g' -e 's/[[:space:]]*$//')
        [ -z "$value" ] || [ "$value" != "$other" ] || refuse "names the development services' $key"
    done
fi

# An archive to upload needs every value: without them it is the v1 app, with no Group Film and no warning. An unsigned
# archive (Scripts/verify-app-clip-size.sh) can be uploaded nowhere.
[ "${ACTION:-}" = install ] && [ "${CODE_SIGNING_ALLOWED:-YES}" != NO ] || exit 0
missing=
for key in IMMERSIA_CONVEX_URL IMMERSIA_CLERK_PUBLISHABLE_KEY IMMERSIA_JOIN_HOST IMMERSIA_SUPPORT_ADDRESS IMMERSIA_APP_GROUP \
    IMMERSIA_V2_ENTITLEMENTS IMMERSIA_CLIP_ENTITLEMENTS IMMERSIA_V2_WITH_CLIP_ENTITLEMENTS; do
    eval "value=\${$key:-}"
    [ -n "$value" ] || missing="$missing $key"
done
[ -z "$missing" ] || refuse "is missing, or sets no$missing"
