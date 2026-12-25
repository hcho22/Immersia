#!/bin/sh
# Decides which parts of validation a change needs, for the job matrix of .github/workflows/native.yml.
#
# A pull request that changes only documents cannot change the app or what its simulator tests drive. It runs the
# packages part alone, which holds the document checks and the tests of the packages, probes and backend, and skips
# harness, ui-text, ui-flows and app (the captain, 2026-10-13, of Markdown). Documents are Markdown, the records under
# Evidence/, which no build or test reads, and the product package's ZIP, which every change to a file of that package
# regenerates and which the packages part compares (Scripts/verify-document-package.sh,
# Evidence/NativeApp/documents-only-scope-104.md). The product site in Web/ is no part of the app either, so a pull
# request that changes only it and documents does the same; the packages part holds the site's own check
# (Scripts/verify-web.sh). Any other file in the change runs all five parts, and so does every push to main, so
# main's own tree always has a full result. Markdown under App or the harness probe counts as code: Xcode bundles
# what it finds in their source directories into what the app builds and its tests run.
#
# Usage: git diff --name-only --no-renames <base> <head> | sh Scripts/validation-scope.sh <event name>
# Prints two GitHub step outputs: `parts`, a JSON list, and `note`, one sentence for the summary check to say.
# The workflow then leaves out a needed part that already passed for the very files it reads
# (Scripts/validation-reuse.py).
set -eu
event=${1:?usage: validation-scope.sh <event name> with the changed paths on standard input}
every='["packages","harness","ui-text","ui-flows","app"]'
if [ "$event" != pull_request ]; then
    printf 'parts=%s\nnote=%s\n' "$every" "Every part ran: only a pull request that changes nothing but documents and the product site may skip all but the packages part."
    exit 0
fi
documents=0
site=0
code=""
while IFS= read -r path; do
    [ -n "$path" ] || continue
    case "$path" in
        App/*|Probes/PopulatedJournalHarness/*) code=$path; break ;;
        Web/*) site=$((site + 1)) ;;
        *.md|Evidence/*|2026-09-29-film-camera-experience-v1-documents.zip) documents=$((documents + 1)) ;;
        *) code=$path; break ;;
    esac
done
skipped="harness, ui-text, ui-flows and app were skipped"
if [ -n "$code" ]; then
    printf 'parts=%s\nnote=%s\n' "$every" "Every part ran: the pull request changes $code, which is not a document."
elif [ "$documents" = 0 ] && [ "$site" = 0 ]; then
    printf 'parts=%s\nnote=%s\n' "$every" "Every part ran: the pull request's changed files could not be listed."
elif [ "$site" = 0 ]; then
    printf 'parts=%s\nnote=%s\n' '["packages"]' "Documents-only pull request ($documents files): $skipped because documents cannot change the app or what its simulator tests drive. The packages part ran, with the document checks."
else
    printf 'parts=%s\nnote=%s\n' '["packages"]' "Pull request changing only the product site in Web/ ($site files) and documents ($documents files): $skipped because neither is part of the app. The packages part ran, with the site and document checks."
fi
