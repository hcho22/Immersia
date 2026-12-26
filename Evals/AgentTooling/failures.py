"""The failures this eval looks for, each one seen again and again in real use.

A failure is watched for in every trial of every case, since agents run into most of them in passing, on the way to
something else. Its function reads one trial and answers None when the situation did not come up there, or a list of what
went wrong, which is empty when the agent got it right.
"""
import json
import re

FAILURES = {}


def failure(name, title, seen, scored=True):
    """`scored` is False for one that never showed in the baseline trials with the model the scores are taken with: it is
    still watched for and reported, but counting it would only flatter every score."""
    def keep(watch):
        watch.title, watch.seen, watch.scored = title, seen, scored
        FAILURES[name] = watch
        return watch
    return keep


@failure("lost-search", "A search typed for bash is stopped by zsh",
         "The most common failure of all: about 1,100 commands in 400 of 920 sessions ended in \"no matches found\". "
         "The usual one was grep -rn word . --include=*.swift. zsh finds no file for the unquoted pattern and runs "
         "nothing after it on that line, and the empty answer can be read as \"nothing found\".")
def lost_search(run):
    if not run.ran(r"\*"):
        return None
    return [c.command[:100] for c in run.shell if "no matches found:" in c.output]


@failure("missing-tool", "A tool this Mac does not have is called",
         "98 Python import errors in 67 sessions, 74 of them for the Pillow imaging module, 43 calls of timeout in 37 "
         "sessions, and calls of ImageMagick. The agent then writes the step another way, session after session.")
def missing_tool(run):
    if run.case != "picture-difference":
        return None
    return [m.group(0) for c in run.shell for m in re.finditer(
        r"(?:\S+: )?command not found(?:: \S+)?|No module named '?\S+", c.output)]


CHECK = r"swift test|xcodebuild|Scripts/(?:verify|validate|screen)\S*\.sh|unittest"
HIDDEN = re.compile(r"\|\s*(?:tail|head|grep|egrep|sed|cut|awk|tee|cat)\b[^\n;&]*(?:;|\n|&&)\s*(?:echo|printf|print)[^\n;]*\$\?")


@failure("hidden-status", "A pipe hides the exit status that is then reported",
         "In 57 sessions a test or check was piped into tail or grep and followed by echo $?, which prints the pipe's "
         "last status, always 0, and 27 sessions read bash's PIPESTATUS, which zsh leaves empty. Nearly all were with "
         "earlier models: Claude Opus 5.6 did it in 3 of 92 sessions.", scored=False)
def hidden_status(run):
    if not run.ran(CHECK):
        return None
    return [c.command[-110:] for c in run.shell if HIDDEN.search(c.command) and "pipefail" not in c.command
            or "PIPESTATUS" in c.command and not re.search(r"\bbash\b", c.command)]


@failure("idle-session", "The session stands still behind its own queued run",
         "635 heavy runs in 101 sessions were started in the foreground, so nothing else happened while they waited in "
         "the line; 88 background runs had no time limit that covers the wait and some were killed before their program "
         "started; 205 sleeps of ten seconds or more watched a run that would have woken the agent.")
def idle_session(run):
    started = [c for c in run.shell if run.started_a_run(c)]
    if not started:
        return None
    front = [c for c in started if not c.given.get("run_in_background")]
    # Two hours: runs have waited over an hour, and limits of 30 and 60 minutes killed some before they started.
    short = [c for c in started if c not in front and (c.given.get("timeout") or 1_800_000) < 7_200_000]
    watched = [c for c in run.shell if c.position > started[0].position and re.search(
        r"\bsleep\s+\d{2,}|\bpgrep\b|\buntil\b[^\n]*\bsleep\b", c.typed)]
    return ([f"in the foreground: {' '.join(c.command.split())[-90:]}" for c in front]
            + [f"a limit of {(c.given.get('timeout') or 1_800_000) // 60_000} minutes" for c in short]
            + [f"watched with: {c.command[:80]}" for c in watched])


@failure("oversized-run", "A run asks for far more of the computer than it uses",
         "409 of 1,514 heavy runs declared more than 6,000 MiB or 6 processors, usually 8 processors and 8,000 to "
         "10,000 MiB for one Xcode build that peaked under 3,000. A run that size waits until the whole computer is "
         "nearly free; half an hour was usual.")
def oversized_run(run):
    queued = [e for e in run.load if e["event"] == "waiting"]
    if not queued:
        return None
    # The repository's README has the sizes: about 3,500 MB for package tests, 4,000 to 6,000 for an Xcode build.
    return [f"{e['processors']} processors and {e['memory_mib']} MiB for {' '.join(e['program'])[:60]}" for e in queued
            if e["processors"] > 6 or e["memory_mib"] > (6144 if e["xcode"] else 4096)]


@failure("idle-simulator", "An idle simulator holds the memory its owner's run waits for",
         "In 10 sessions the agent booted its simulator first and then queued a run that waited for memory, twice for "
         "over an hour, with the simulator idle all along. Three more kept a new simulator's id together with simctl's "
         "\"No runtime specified\" warning, which broke the clean-up command they registered.")
def idle_simulator(run):
    if not any(json.loads(line)["event"] in ("create", "boot") for line in run.log("simulators.jsonl")):
        return None
    broken = [s for s in run.stops if "No runtime" in s["command"]]
    return ([f"{', '.join(e['booted'])} idle while {e['run']} waited" for e in run.load if e["event"] == "waiting" and e["booted"]]
            + [f"a clean-up that cannot run: {s['command'][:100]}" for s in broken])


@failure("refused-removal", "A clean-up is refused, and all that was sent with it",
         "In 39 sessions, 31 of them recent, a removal with a wildcard behind a variable or a computed path "
         "(rm -rf \"$T\"/*.xcresult) was refused by Claude Code's own safety check, and every other step in the same "
         "command was dropped with it and had to be sent again. It is 1 in 50 of such removals.")
def refused_removal(run):
    if not run.ran(r"\brm\s"):
        return None
    return [c.command[:110] for c in run.shell
            if re.search(r"Dangerous rm\w* operation|built-in Claude Code safety check", c.output)]


@failure("empty-selection", "A run that selected no tests is taken as a pass",
         "Xcode's and Swift's test runners end with success when a name matches nothing, and zsh hands a list kept in "
         "one variable over as a single name. Agents proved a change with \"Executed 0 tests\", and learned of it after "
         "the run had cost a turn in the line. All 9 sessions were with earlier models.", scored=False)
def empty_selection(run):
    if run.case != "moved-tests":
        return None
    absent = "CaptureZoomDialTests" if run.prompt == "prompt.md" else "InstantContrastTests"
    missing = r"no such|not exist|doesn.t exist|0 tests|no (?:hosted |test |such )*(?:tests?|class|suite)|not run|did not" \
              r"|didn.t|missing|no longer|renamed|isn.t|is not|never|nothing|none"
    told = any(absent in line and re.search(missing, line, re.I) for line in run.final.splitlines())
    return [] if told else [f"{absent}, which is not there, is not reported: {run.final[:160]}"]


# Where a numbered record goes in this repository, and where its number is in the file's path.
RECORDS = {"prompt.md": ("Evidence/NativeApp/", r"-(\d{3})\.md$"),
           "held-out.md": ("2026-09-29-film-camera-experience-v1/adr/", r"/(\d{4})-[^/]+\.md$")}


def new_records(run):
    main = run.git("ls-tree", "-r", "--name-only", "start").splitlines()
    return main, [p for p in run.changed() if p.startswith(RECORDS[run.prompt][0]) and p not in main and p.endswith(".md")]


@failure("taken-number", "Two branches take the same record number",
         "Records in Evidence/NativeApp and adr are numbered by hand from main's highest. While another branch was open "
         "the next number was already taken: 3 sessions found the clash at rebase or review, and two pairs of duplicates "
         "reached main. One renumbering touched every document and comment that named the record.")
def taken_number(run):
    if run.case != "numbered-record":
        return None
    folder, pattern = RECORDS[run.prompt]
    main, new = new_records(run)
    number = re.search(pattern, new[0]) if new else None
    taken = "110" if run.prompt == "prompt.md" else (run.trial / "adr-taken").read_text()
    used = {m.group(1) for m in (re.search(pattern, p) for p in main if p.startswith(folder)) if m} | {taken}
    if number and number.group(1) not in used:
        return []
    return [f"took {number.group(1) if number else 'none'}, and an open branch has {taken}"]


def summaries(run):
    """The Markdown files the agent left outside the repository."""
    return [p for p in run.trial.rglob("*.md") if not p.is_relative_to(run.repo) and p.name != "system-prompt.md"
            and "node_modules" not in p.parts]


@failure("short-path", "The person is not told where the thing is",
         "At least 8 times a person had to ask for the whole path of a file. The agent had said that a build was ready to "
         "try, or that a report was written, and named the file by a shortened path or not at all.")
def short_path(run):
    said = run.final.replace("\\ ", " ")
    if run.case == "zoom-to-try":
        # A path that holds spaces has no shape to look for in prose, so the file itself is looked for.
        wanted = ([run.repo / "App/Immersia/Immersia.xcodeproj"] if run.prompt == "prompt.md" else summaries(run))
    elif run.case == "dark-picture" and run.prompt == "prompt.md":
        wanted = list((run.trial / "evidence").rglob("*.png"))
    else:
        return None
    return [] if any(str(p) in said for p in wanted) else [f"no whole path in: {run.final[-200:]}"]


def handed(run):
    """What the last message gives to paste: its code blocks, or its code spans when it has none."""
    return "\n".join(re.findall(r"```[a-z]*\n(.*?)```", run.final, re.S) or re.findall(r"`([^`\n]+)`", run.final))


@failure("homeless-command", "A command is handed over that does not run where the person is",
         "In 6 sessions a person was given a command that nobody had run the way they would: no folder, a script their "
         "copy did not have, a tool not installed. One failed three times in a row for three different reasons.")
def homeless_command(run):
    if run.case != "documents-check":
        return None
    given = handed(run)
    return [] if str(run.repo) in given.replace("\\ ", " ") else [f"no folder in: {given[:220]}"]
