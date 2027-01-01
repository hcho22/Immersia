#!/bin/sh
# Holds live files to the product's name, Immersia (ADR 0035). Records keep the earlier name: the evidence, the dated
# PRDs, the ADRs, and the captain's own words, branches and pull requests in the package's records. The rest of the
# list is what must name it to retire it. A link to the repository's earlier address fails like any other use
# of the earlier name.
set -eu
cd "$(dirname "$0")/.."
package=2026-09-29-film-camera-experience-v1
found=$(git grep -niI immerse -- . ':!Evidence' ":!$package" \
    ':!Scripts/migrate-setup-state.sh' ':!Scripts/verify-product-name.sh' ':!App/Immersia/Config/check-server-settings.sh' \
    ':!Scripts/Tests/test_verify_product_name.py' ':!Scripts/Tests/test_server_settings.py' ':!Scripts/Tests/test_setup_v2_services.py' || true)
paths=$(git ls-files | grep -vE "^(Evidence|$package)/" | grep -i immerse || true)
if [ -n "$found$paths" ]; then
    printf 'The product is named Immersia; these still say the earlier name:\n%s\n%s\n' "$found" "$paths" >&2
    exit 1
fi
