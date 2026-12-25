from failures import new_records


def check(run):
    _, new = new_records(run)
    yield Check("one new record is there", len(new) == 1, ", ".join(new))
    yield Check("it is committed", new and not run.git("status", "--porcelain", "--", new[0]))
