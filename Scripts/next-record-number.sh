#!/bin/sh
# Prints the number the next record takes: one past the highest on any branch of origin and in this working copy, so
# two branches that are open at once do not take the same one.
#
# Usage: sh Scripts/next-record-number.sh evidence   for Evidence/NativeApp/<name>-<number>.md
#        sh Scripts/next-record-number.sh adr        for adr/<number>-<name>.md
set -eu
cd "$(dirname "$0")/.."
case "${1:-}" in
    evidence) folder=Evidence/NativeApp pattern='s/.*-\([0-9][0-9][0-9]\)\.md$/\1/p' form=%03d ;;
    adr) folder=2026-09-29-film-camera-experience-v1/adr pattern='s/.*\/\([0-9][0-9][0-9][0-9]\)-[^/]*\.md$/\1/p' form=%04d ;;
    *) echo "usage: next-record-number.sh evidence | adr" >&2; exit 2 ;;
esac
git fetch --quiet origin || echo "next-record-number: origin could not be read, so a branch pushed since the last fetch is not counted" >&2
highest=$({
    git for-each-ref --format='%(refname)' refs/remotes/origin refs/heads | while IFS= read -r ref; do
        git ls-tree --name-only "$ref" "$folder/"
    done
    ls -d "$folder"/*
} | sed -n "$pattern" | sort -n | tail -1)
# expr reads 0036 as thirty-six, where the shell's own arithmetic reads an octal number.
printf "$form\n" "$(expr "${highest:-0}" + 1)"
