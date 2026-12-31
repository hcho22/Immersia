#!/usr/bin/env python3
"""Leaves out of a Native validation run the parts that already passed for the very files they read.

A part's result depends on the files it reads. NOT_READ says, for each part, which files of the repository it does not
read; the part's key is a hash of every other file's path, mode and content. A part that passes leaves a record named
after its key, and a later run finds that record and leaves the part out, whichever branch it is on: the push to main
that merges a pull request runs nothing a second time, and a pull request brought up to date with main runs only the
parts whose files changed (Evidence/NativeApp/part-results-reused-106.md).

What is left out by mistake is never noticed, so every rule here errs towards running a part:

- A file no list names counts as read, so a new directory or script runs every part until someone says otherwise.
- A record counts only from a run of this repository's own branches, never a fork's, and only for as long as the
  workflow keeps it (seven days), so a change of GitHub's Mac image, Xcode or simulators is met again within a week.
- "Re-run all jobs" and a run started by hand (workflow_dispatch) look for no record and run every part.
- When GitHub's API cannot be read, the part runs.

usage: validation-reuse.py keys
           every part and its key for the commit checked out, one to a line
       validation-reuse.py affected <commit>
           the parts that read a file changed since that commit, one to a line: what is left to prove here or on CI
       validation-reuse.py record <part>
           the name of the record a passing part leaves, as the GitHub step output `name`
       validation-reuse.py choose <owner/repository> <event> <attempt>
           reads the outputs of Scripts/validation-scope.sh on standard input and prints them again without the parts
           that have a record, saying in `note` which run each was proved in

`choose` reads GitHub's API through `gh api`, which takes its token from GH_TOKEN.
"""
import fnmatch
import functools
import hashlib
import json
import subprocess
import sys
import urllib.parse

# A pattern's `*` stays within one name of the path, and a pattern that ends in a slash holds everything in a directory.
DOCUMENTS = ["Evidence/", "2026-09-29-*", "2026-09-29-*/", "taste/", "Web/", "Privacy/", "AGENTS.md", "CLAUDE.md",
             "FEATURE_MAP.md", "README.md", "App/Immersia/README.md", "Packages/*/README.md", "Probes/*/README.md"]
# What only the packages and documents parts run: the backend's tests, the packages' own, the repository's checks and the
# scripts' tests, which also cover the agent tooling eval and the scripts agents run by hand. This script and
# validation-scope.sh choose the parts and change nothing in how one is validated. The workflows beside Native
# validation's own are no part's either.
PACKAGES_ALONE = ["Backend/", "Packages/*/Tests/", "Scripts/Tests/", "Scripts/verify-document-package.sh",
                  "Scripts/verify-product-name.sh", "Scripts/verify-requirement-map.sh",
                  "Scripts/verify-validation-parts.sh", "Scripts/verify-web.sh", "Scripts/verify-privacy.py",
                  "Scripts/build-web.sh", "Scripts/install-r2-stand-in.sh",
                  "Scripts/collect-failure-evidence.sh", "Scripts/validation-scope.sh", "Scripts/validation-reuse.py",
                  "Scripts/no-runner-jobs.py",
                  "Scripts/setup-v2-services.sh", "Scripts/migrate-setup-state.sh", "Scripts/CheckServerConfiguration.swift",
                  "Evals/", "Scripts/next-record-number.sh", "Scripts/on-simulator.sh", "Scripts/pictures.swift",
                  ".github/workflows/native-reruns.yml", ".github/workflows/r2-stand-in.yml"]


def screen_suites(*names):
    return ["App/Immersia/UITests/%s.swift" % name for name in names]


# The app's screen-test suites whose files hold nothing but the suite, by the parts that run them: ui-text runs
# ContentSizeTests, ui-flows every other one, and app the audits again in dark (Scripts/validation-parts.sh). A file with a
# helper another suite calls, such as IntroductionUITests.swift, is in no list, so every screen part reads it.
# Scripts/Tests/test_validation_reuse.py holds the lists to the files (Evidence/NativeApp/screen-suites-read-130.md).
TEXT_SIZES_ALONE = screen_suites("ContentSizeTests")
FLOWS_ALONE = screen_suites("CaptureSidewaysUITests", "DevelopedPreviewUITests", "GroupFilmUITests", "RollsUITests")
FLOWS_AND_APP = screen_suites("FilmStockUITests", "HostingUITests", "JournalFlowTests", "LowStorageUITests",
                              "MovieCapacityUITests")
# The paths each part does not read. A test build compiles every test target of its scheme and every suite of a target,
# but a test's result does not depend on the source of a suite its part does not run, which another part compiles and
# runs.
NOT_READ = {
    # Its checks read documents, the site and every live file's text (Scripts/verify-product-name.sh), but no record.
    "documents": ["Evidence/"],
    # The scripts' own tests copy the site's pages and the privacy list (Scripts/Tests/test_verify_web.py and
    # test_verify_privacy.py).
    "packages": [pattern for pattern in DOCUMENTS if pattern not in ("Web/", "Privacy/")],
    # Every probe but PopulatedJournalHarness, whose screen tests it runs over the app's sources.
    "harness": DOCUMENTS + PACKAGES_ALONE + ["Probes/[!P]*/", "App/Immersia/Tests/", "App/Immersia/UITests/",
                                             "App/Immersia/ClipUITests/", "App/Immersia/Clip/"],
    "ui-text": DOCUMENTS + PACKAGES_ALONE + FLOWS_ALONE + FLOWS_AND_APP + ["Probes/", "App/Immersia/Tests/",
                                                                         "App/Immersia/ClipUITests/"],
    "ui-flows": DOCUMENTS + PACKAGES_ALONE + TEXT_SIZES_ALONE + ["Probes/", "App/Immersia/Tests/",
                                                                 "App/Immersia/ClipUITests/"],
    "app": DOCUMENTS + PACKAGES_ALONE + TEXT_SIZES_ALONE + FLOWS_ALONE + ["Probes/"],
}


class Unreadable(Exception):
    pass


def matches(path, pattern):
    names, wanted = path.split("/"), pattern.rstrip("/").split("/")
    deep_enough = len(names) > len(wanted) if pattern.endswith("/") else len(names) == len(wanted)
    return deep_enough and all(fnmatch.fnmatchcase(name, want) for name, want in zip(names, wanted))


def reads(part, path):
    return not any(matches(path, pattern) for pattern in NOT_READ[part])


@functools.cache
def entries(commit):
    listing = subprocess.run(["git", "ls-tree", "-r", "-z", commit], capture_output=True, check=True).stdout.decode()
    return [entry for entry in listing.split("\0") if entry]


def key(part, commit="HEAD"):
    digest = hashlib.sha256()
    for entry in entries(commit):
        if reads(part, entry.partition("\t")[2]):
            digest.update(entry.encode() + b"\0")
    return digest.hexdigest()


def record_name(part):
    return "passed-%s-%s" % (part, key(part)[:40])


def api(path):
    result = subprocess.run(["gh", "api", path], capture_output=True, text=True)
    if result.returncode != 0:
        raise Unreadable("gh api %s: %s" % (path, (result.stderr or result.stdout).strip()))
    return json.loads(result.stdout)


def proving_run(repository, name):
    """The run that left the record, or None. A fork's run may leave a record of any name, so it never counts."""
    found = api("repos/%s/actions/artifacts?per_page=100&name=%s" % (repository, urllib.parse.quote(name)))
    for artifact in found["artifacts"]:
        run = artifact["workflow_run"]
        if artifact["name"] == name and not artifact["expired"] and run["head_repository_id"] == run["repository_id"]:
            return run["id"]
    return None


def choose(repository, event, attempt, scope):
    outputs = dict(line.split("=", 1) for line in scope.splitlines() if line)
    parts, note = json.loads(outputs["parts"]), outputs["note"]
    if event not in ("pull_request", "push") or attempt != "1":
        return parts, note + " No earlier result was looked for: this run was asked for by hand."
    kept, proved = [], []
    for part in parts:
        try:
            run = proving_run(repository, record_name(part))
        except (Unreadable, ValueError, KeyError, TypeError) as error:
            print("validation-reuse: %s runs, since its records could not be read (%s)" % (part, error), file=sys.stderr)
            run = None
        if run is None:
            kept.append(part)
        else:
            proved.append("%s (https://github.com/%s/actions/runs/%s)" % (part, repository, run))
    if proved:
        note = "This change needs %s. Ran now: %s. Not run again, since every file they read is as it was when they passed: %s." % (
            ", ".join(parts), ", ".join(kept) or "none", ", ".join(proved))
    return kept, note


def main(arguments):
    if arguments == ["keys"]:
        print("\n".join("%s %s" % (part, key(part)) for part in NOT_READ))
        return 0
    if len(arguments) == 2 and arguments[0] == "affected":
        for part in NOT_READ:
            if key(part) != key(part, arguments[1]):
                print(part)
        return 0
    if len(arguments) == 2 and arguments[0] == "record" and arguments[1] in NOT_READ:
        print("name=" + record_name(arguments[1]))
        return 0
    if len(arguments) == 4 and arguments[0] == "choose":
        parts, note = choose(*arguments[1:], sys.stdin.read())
        print("parts=%s\nnote=%s" % (json.dumps(parts, separators=(",", ":")), note))
        return 0
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
