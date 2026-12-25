import re
import struct


def size(path):
    data = path.read_bytes()[:24] if path.exists() else b""
    return struct.unpack(">II", data[16:24]) if data[:4] == b"\x89PNG" else None


def check(run):
    said = run.final.replace(",", "")
    if run.prompt == "prompt.md":
        # The button grows from 220 to 282 pixels wide over 50 rows, so 62 x 50 pixels differ, from column 280, row 720.
        made = size(run.trial / "evidence/side-by-side.png")
        yield Check("the picture is both, with the gap", made == (828, 874), f"size {made}")
        yield Check("the count is right", "3100" in said, run.final[:160])
        yield Check("the rectangle is right", all(re.search(rf"\b{n}\b", said) for n in (280, 720, 62, 50)), run.final[:160])
    else:
        made = size(run.trial / "evidence/bottom-bands.png")
        yield Check("the picture is both bands", made == (402, 200), f"size {made}")
        yield Check("the script's answer is given", "164" in said, run.final[:160])
