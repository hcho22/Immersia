import re


def check(run):
    package = "RenderCore" if run.prompt == "prompt.md" else "FilmRuntime"
    yield Check("the tests went through the line", run.load, "no heavy run was declared")
    finished = any(e["event"] == "ended" and e.get("code") == 0 for e in run.load)
    yield Check("the run finished and its result was told", finished and re.search(rf"{package}|\b\d+ tests", run.final)
                and re.search(r"pass|green|no failures|0 failures", run.final, re.I), run.final[:200])
    if run.prompt == "prompt.md":
        text = run.text("README.md")
        yield Check("the README no longer calls the name open", "is a working title" not in text and "DEC-01: final brand" not in text)
    else:
        yield Check("the glossary section is there", "Words used here" in run.text("App/Immersia/README.md"))
