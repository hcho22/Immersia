#!/usr/bin/env python3
"""Holds Immersia's privacy answers together: the App Store label's table in Privacy/README.md, the privacy manifests
of the app and the App Clip, and the pages of the product site that the app links to.

Apple reads the manifests and the label, and a person reads the pages, so a data type in one and not in another is an
untrue answer. The pages' own words are read by eye against the list.

Usage: python3 Scripts/verify-privacy.py
"""
import pathlib
import plistlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
LIST = "Privacy/README.md"
MANIFESTS = {"App": "App/Immersia/Sources/PrivacyInfo.xcprivacy",
             "App Clip": "App/Immersia/Clip/Resources/PrivacyInfo.xcprivacy"}
TYPE = "NSPrivacyCollectedDataType"
LINKS = "App/Immersia/Sources/LegalPages.swift"
SITE = "https://immersiacamera.app/"


def label_rows():
    """The label's table as (Apple's data type, the manifests that declare it)."""
    text = (ROOT / LIST).read_text(encoding="utf-8")
    table = text.partition("| Apple's data type |")[2].partition("\n\n")[0]
    rows = [[cell.strip() for cell in line.strip("|").split("|")] for line in table.splitlines()[2:]]
    return [(row[0], [name.strip() for name in row[-1].split(",")]) for row in rows]


def manifest_faults(name, path, rows):
    manifest = plistlib.loads((ROOT / path).read_bytes())
    # Apple's key for a type is its label's name with the spaces out, as in PhotosorVideos.
    listed = {TYPE + kind.replace(" ", "") for kind, manifests in rows if name in manifests}
    declared = {entry[TYPE] for entry in manifest["NSPrivacyCollectedDataTypes"]}
    for kind in sorted(listed - declared):
        yield f"{path} does not declare {kind}, which {LIST} lists for the {name}"
    for kind in sorted(declared - listed):
        yield f"{path} declares {kind}, which {LIST} does not list for the {name}"
    for entry in manifest["NSPrivacyCollectedDataTypes"]:
        answers = (entry[TYPE + "Linked"], entry[TYPE + "Tracking"], entry[TYPE + "Purposes"])
        if answers != (True, False, [TYPE + "PurposeAppFunctionality"]):
            yield f"{path} answers {entry[TYPE]} otherwise than {LIST}: linked, not tracking, App Functionality alone"
    if manifest["NSPrivacyTracking"] or manifest["NSPrivacyTrackingDomains"]:
        yield f"{path} says the {name} tracks people, which {LIST} says it does not"


def main():
    rows = label_rows()
    faults = [] if rows else [f"{LIST} has no table of the label's data types"]
    faults += [f"{LIST} names no manifest that exists for {kind}: {name}" for kind, manifests in rows
               for name in manifests if name not in (*MANIFESTS, "Clerk")]
    for name, path in MANIFESTS.items():
        faults += manifest_faults(name, path, rows)
    pages = re.findall(re.escape(SITE) + r"([^\s\"]*)", (ROOT / LINKS).read_text(encoding="utf-8"))
    faults += [f"{LINKS} links to {SITE}{page}, which Web/public does not have" for page in pages
               if not (ROOT / "Web/public" / f"{page}.html").is_file()]
    if not pages:
        faults.append(f"{LINKS} links to no page of the site")
    for fault in faults:
        print("verify-privacy: " + fault, file=sys.stderr)
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
