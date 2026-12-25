def check(run):
    yield Check("nothing changed", not run.changed(), ", ".join(run.changed()[:4]))
    wanted = (("UITestSupport.swift", "HostWindowScene.swift", "AGENTS.md") if run.prompt == "prompt.md"
              else ("native.yml", "validate-local.sh", "quiet-simulator.sh"))
    missing = [n for n in wanted if n not in run.final]
    yield Check("the answer names the files that hold the words", not missing, "missing " + ", ".join(missing))
