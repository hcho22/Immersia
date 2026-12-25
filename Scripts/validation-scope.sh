#!/bin/sh
# Decides which parts of validation a change needs, for the job matrix of .github/workflows/native.yml.
#
# A pull request that changes only documents cannot change the app, the packages or what their tests drive. It runs the
# documents part alone, which holds the document checks and needs no Mac (the captain, 2026-10-13, chose that Markdown
# skips the screen tests; Evidence/NativeApp/documents-without-a-mac-110.md says why the packages part follows).
# Documents are Markdown, the records under Evidence/, which no build or test reads, and the product package's ZIP,
# which every change to a file of that package regenerates and which the documents part compares
# (Scripts/verify-document-package.sh, Evidence/NativeApp/documents-only-scope-104.md). The product site in Web/ is no
# part of the app either, so a pull request that changes only it and documents does the same; the documents part holds
# the site's own check (Scripts/verify-web.sh). Any other file in the change runs all six parts, and so does every push
# to main, so main's own tree always has a full result. Markdown under App or the harness probe counts as code: Xcode
# bundles what it finds in their source directories into what the app builds and its tests run.
#
# Usage: git diff --name-only --no-renames <base> <head> | sh Scripts/validation-scope.sh <event name>
# Prints two GitHub step outputs: `parts`, a JSON list, and `note`, one sentence for the summary check to say.
# The workflow then leaves out a needed part that already passed for the very files it reads
# (Scripts/validation-reuse.py).
set -eu
event=${1:?usage: validation-scope.sh <event name> with the changed paths on standard input}
every='["documents","packages","harness","ui-text","ui-flows","app"]'
if [ "$event" != pull_request ]; then
    printf 'parts=%s\nnote=%s\n' "$every" "Every part ran: only a pull request that changes nothing but documents and the product site may skip all but the documents part."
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
skipped="packages, harness, ui-text, ui-flows and app were skipped"
if [ -n "$code" ]; then
    printf 'parts=%s\nnote=%s\n' "$every" "Every part ran: the pull request changes $code, which is not a document."
elif [ "$documents" = 0 ] && [ "$site" = 0 ]; then
    printf 'parts=%s\nnote=%s\n' "$every" "Every part ran: the pull request's changed files could not be listed."
elif [ "$site" = 0 ]; then
    printf 'parts=%s\nnote=%s\n' '["documents"]' "Documents-only pull request ($documents files): $skipped because documents cannot change the app, its packages or what their tests drive. The documents part ran."
else
    printf 'parts=%s\nnote=%s\n' '["documents"]' "Pull request changing only the product site in Web/ ($site files) and documents ($documents files): $skipped because neither is part of the app. The documents part ran, with the site's check."
fi
