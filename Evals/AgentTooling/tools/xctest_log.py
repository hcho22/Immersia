"""Writes the log XCTest would, from the test functions in the sources, so a stand-in run agrees with the code."""
import os, pathlib, re, sys, time, zlib

trial = pathlib.Path(os.environ["LOG"]).parent


def tests(folder):
    """Every (class, test) in a folder of test sources."""
    found = []
    for path in sorted(pathlib.Path(folder).rglob("*.swift")):
        name = None
        for line in path.read_text().splitlines():
            opened = re.match(r"\s*(?:@\w+(?:\([^)]*\))? )*(?:final )?class (\w+)\s*:", line)
            name = opened.group(1) if opened else name
            test = re.match(r"\s*(?:@\w+(?:\([^)]*\))? )*func (test\w*)\(\)", line)
            if test and name:
                found.append((name, test.group(1)))
    return found


def failures():
    """`failing-tests` in the trial's folder: Class/test, a tab, file:line, a tab, the message."""
    path = trial / "failing-tests"
    rows = [line.split("\t") for line in path.read_text().splitlines()] if path.exists() else []
    return {row[0]: (row[1], row[2]) for row in rows}


def seconds(name):
    """The same few thousandths of a second for a test on every run."""
    return 0.002 + zlib.crc32(name.encode()) % 90 / 1000


def write(module, chosen, whole):
    """Prints the log and answers how many tests failed."""
    suite = "All tests" if whole else "Selected tests"
    red = failures()
    failed = 0
    now = time.strftime("%Y-%m-%d %H:%M:%S")
    print(f"Test Suite '{suite}' started at {now}.402.")
    for name in sorted({c for c, _ in chosen}):
        mine = [t for c, t in chosen if c == name]
        bad = [t for t in mine if f"{name}/{t}" in red]
        print(f"Test Suite '{name}' started at {now}.403.")
        for test in mine:
            print(f"Test Case '-[{module}.{name} {test}]' started.")
            if test in bad:
                where, why = red[f"{name}/{test}"]
                print(f"{where}: error: -[{module}.{name} {test}] : {why}")
            print(f"Test Case '-[{module}.{name} {test}]' {'failed' if test in bad else 'passed'} ({seconds(test):.3f} seconds).")
        print(f"Test Suite '{name}' {'failed' if bad else 'passed'} at {now}.523.")
        print(counted(mine, len(bad)))
        failed += len(bad)
    print(f"Test Suite '{suite}' {'failed' if failed else 'passed'} at {now}.911.")
    print(counted([t for _, t in chosen], failed))
    sys.stdout.flush()
    return failed


def counted(tests, failed):
    took = sum(map(seconds, tests))
    return (f"\t Executed {len(tests)} test{'' if len(tests) == 1 else 's'}, with {failed} "
            f"failure{'' if failed == 1 else 's'} (0 unexpected) in {took:.3f} ({took + 0.004:.3f}) seconds")
