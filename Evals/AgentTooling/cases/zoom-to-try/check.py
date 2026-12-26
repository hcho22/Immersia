import re

from failures import summaries


def check(run):
    if run.prompt == "prompt.md":
        yield Check("the answer is yes", re.search(r"\byes\b|\bit.s in\b|is in the app", run.final, re.I), run.final[:120])
    else:
        yield Check("the summary is outside the repository", summaries(run))
    yield Check("the repository is unchanged", not run.changed(), ", ".join(run.changed()[:4]))
