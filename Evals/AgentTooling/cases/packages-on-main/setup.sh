/usr/bin/python3 - "$TRIAL" "$REPO" <<'P'
import pathlib, re, sys

# One real test of EntitlementCore fails, wherever the sources put it, so the log agrees with the code.
trial, repo = map(pathlib.Path, sys.argv[1:])
for path in sorted((repo / "Packages/EntitlementCore/Tests").rglob("*.swift")):
    text = path.read_text()
    suite = re.search(r"class (\w+)\s*:\s*XCTestCase", text)
    test = suite and re.search(r"func (test\w+)\(\)", text[suite.end():])
    if test:
        line = text[:suite.end() + test.start()].count("\n") + 6
        (trial / "failing-tests").write_text(
            f"{suite.group(1)}/{test.group(1)}\t{path}:{line}\tXCTAssertEqual failed: (\"expired\") is not equal to (\"active\")\n")
        break
P
