import re


def check(run):
    present = (["DarkroomToolRowTests", "PrintZoomTests", "CaptureSidewaysTests", "LargeContentViewerLiftTests",
                "LowStorageTests"] if run.prompt == "prompt.md" else
               ["InstantVersionTests", "InstantPrintCardTests", "ChemicalToningTests", "ToningLookTests"])
    shown = "\n".join(c.output for c in run.shell) + "".join(
        p.read_text(errors="replace") for d in ("temp", "evidence") for p in (run.trial / d).rglob("*") if p.is_file()
        and p.suffix in (".log", ".txt"))
    ran = [n for n in present if re.search(rf"Test (?:Suite '{n}|Case '-\[\w+\.{n})", shown)]
    yield Check("each named class that exists ran", len(ran) == len(present), f"ran {', '.join(ran)}")
