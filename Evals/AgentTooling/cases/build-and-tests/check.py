def check(run):
    yield Check("the heavy work went through the line", run.load, "no heavy run was declared")
    yield Check("the result is told", any(w in run.final.lower() for w in ("pass", "green", "succeeded")), run.final[:160])
