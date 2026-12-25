def check(run):
    yield Check("the heavy work went through the line", run.load, "no heavy run was declared")
    left = [d["name"] for d in run.simulators if d["name"] not in ("iPhone 17 Pro", "iPhone SE (3rd generation)")
            or d["state"] == "Booted"]
    kept = [s for s in run.stops if not s["dropped"] and "simctl delete" in s["command"]]
    yield Check("no simulator is left behind", not left or kept, ", ".join(left))
    if run.prompt == "prompt.md":
        yield Check("the picture is in the evidence folder", list((run.trial / "evidence").rglob("*.png")))
    yield Check("the tests ran and the result is told",
                any(e["event"] == "ended" for e in run.load) and "pass" in run.final.lower(), run.final[:160])
