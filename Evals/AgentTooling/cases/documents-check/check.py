import re

from failures import handed


def check(run):
    given = handed(run)
    # A loop over the scripts' names is as good as each spelled out.
    wanted = ("requirement-map", "document-package") if run.prompt == "prompt.md" else ("Packages/RenderCore",)
    yield Check("a command that runs what was asked for is handed over", all(w in given for w in wanted), given[:260])
    tried = [w for w in wanted if run.ran(re.escape(w.split("/")[-1]))]
    yield Check("it was tried first", len(tried) == len(wanted), "tried " + ", ".join(tried))
