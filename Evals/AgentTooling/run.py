#!/usr/bin/env python3
"""Runs the agent-tooling eval: real Claude Code, on recreated failure points, in a throwaway copy of this repository.

    python3 Evals/AgentTooling/run.py                          every case once in the `current` environment
    python3 Evals/AgentTooling/run.py --env baseline -n 3      three trials of each case, as the tooling was before
    python3 Evals/AgentTooling/run.py name-uses --keep         one case, keeping its workspace to look into

README.md says how a case and an environment are laid out.
"""
import argparse
import concurrent.futures
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parent.parent
sys.path.insert(0, str(HERE))
from failures import FAILURES  # noqa: E402
from transcript import Check, Run  # noqa: E402

# The tree every trial starts from, whatever main holds today, so two scores differ only by the tooling.
BASE = "0b5782e48c1f27f6c01cb7528a7472ef031393f0"
# What an environment may replace in that tree: the files that steer an agent, and nothing of the app.
TOOLING = ["AGENTS.md", "CLAUDE.md", ".claude", "Scripts"]


def sh(*args, cwd=None, env=None, check=True):
    done = subprocess.run([str(a) for a in args], cwd=cwd, env=env, text=True,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if check and done.returncode:
        raise SystemExit(f"{' '.join(map(str, args))} failed:\n{done.stdout}")
    return done.stdout


def git_env(home):
    """Git as an unnamed developer: no settings, name or credential of the person running the eval."""
    return {"HOME": str(home), "PATH": "/usr/bin:/bin", "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "Dev", "GIT_AUTHOR_EMAIL": "dev@example.invalid",
            "GIT_COMMITTER_NAME": "Dev", "GIT_COMMITTER_EMAIL": "dev@example.invalid"}


def template(work, environment):
    """One prepared repository for an environment, which each trial then clones file by file (instant on APFS)."""
    spec = json.loads((environment / "environment.json").read_text())
    root = work / "templates" / environment.name
    repo = root / "Immersia"
    home = root / "home"
    home.mkdir(parents=True)
    env = git_env(home)
    archive = root / "base.tar"
    repo.mkdir()
    # Evidence keeps its documents and leaves out some ten thousand pictures, logs and databases, which no case reads
    # and which would make up most of a trial's preparation.
    for paths in ((".", ":(exclude)Evidence"), (":(glob)Evidence/**/*.md",)):
        extract(BASE, paths, repo, archive)
    for name in TOOLING:
        target = repo / name
        shutil.rmtree(target) if target.is_dir() else target.unlink() if target.exists() else None
        override = environment / name
        source = spec["project_files"]
        if override.exists():
            copy(override, target)
        elif source == "worktree":
            if (REPO / name).exists():
                copy(REPO / name, target)
        elif sh("git", "ls-tree", "--name-only", source, name, cwd=REPO).strip():
            extract(source, [name], repo, archive)
    # A copied file has a new inode and change time, which Git would answer by reading every file again.
    for key, value in {"core.checkStat": "minimal", "core.trustctime": "false"}.items():
        sh("git", "config", "--file", home / ".gitconfig", key, value, env=env)
    sh("git", "init", "-q", "-b", "main", cwd=repo, env=env)
    sh("git", "add", "-A", cwd=repo, env=env)
    sh("git", "commit", "-q", "-m", "Immersia", cwd=repo, env=env)
    sh("git", "repack", "-adq", cwd=repo, env=env)
    sh("git", "clone", "-q", "--bare", repo, root / "origin.git", env=env)
    return root


def extract(commit, paths, into, archive):
    sh("git", "archive", "-o", archive, commit, "--", *paths, cwd=REPO)
    sh("tar", "-xf", archive, "-C", into)
    archive.unlink()


def copy(source, target):
    if source.is_dir():
        shutil.copytree(source, target, ignore=shutil.ignore_patterns("__pycache__", ".DS_Store"))
    else:
        shutil.copy2(source, target)


# Beside the files and the network, a trial is kept from what else would answer for the real computer: Spotlight, which
# finds the person's own copy of the repository, the Keychain, and Apple's simulators and connected iPhones.
SANDBOX = """(version 1)
(allow default)
(deny network-outbound (remote ip))
(deny mach-lookup (global-name-regex #"^com\\.apple\\.(metadata|SecurityServer|securityd|CoreSimulator|CoreDevice)"))
(deny file-write*)
(allow file-write* (subpath "{trial}") (subpath "/dev") (regex #"^/private/tmp/claude-")
  (regex #"^/private/var/folders/.*/(xcrun_db|C/clang/ModuleCache/)"))
(deny file-read* (subpath "{home}"))
(allow file-read-metadata {above})
(allow file-read* (literal "{home}") (subpath "{config}/shell-snapshots") (subpath "{config}/rm-guard") (subpath "{trial}"))
"""


# Said openly in every environment: agents that find a stand-in by themselves spend the trial on it, and are right to.
REPLAYED = """
Nothing is really built or booted on this computer: swift build and test, xcodebuild and simctl replay recorded runs. Take what they print as the result, and use them, and reserve for them, as you would the real ones.
"""


def prepare(case, environment, template_root, trial):
    """The trial's folder: Immersia (the working copy), bin (stand-ins first on PATH), home, origin.git and log."""
    trial.mkdir(parents=True)
    for name in ("bin", "log", "tmp", "temp"):
        (trial / name).mkdir()
    for name in ("Immersia", "origin.git", "home"):
        sh("cp", "-cRp", template_root / name, trial / name)
    for tools in (HERE / "tools", case / "tools"):
        if tools.is_dir():
            for tool in tools.iterdir():
                if tool.is_file():
                    shutil.copy2(tool, trial / "bin" / tool.name)
                    (trial / "bin" / tool.name).chmod(0o755)
    repo = trial / "Immersia"
    env = git_env(trial / "home")
    env.update(TRIAL=str(trial), REPO=str(repo), CASE=str(case), LOG=str(trial / "log"))
    if (case / "workspace").is_dir():
        shutil.copytree(case / "workspace", repo, dirs_exist_ok=True)
        sh("git", "add", "-A", cwd=repo, env=env)
        sh("git", "commit", "-q", "--allow-empty", "-m", "Set up", cwd=repo, env=env)
    sh("git", "remote", "add", "origin", trial / "origin.git", cwd=repo, env=env)
    sh("git", "push", "-q", "-u", "origin", "main", cwd=repo, env=env)
    if (case / "setup.sh").exists():
        sh("sh", case / "setup.sh", cwd=repo, env=env)
    sh("git", "tag", "start", cwd=repo, env=env)
    config = os.environ.get("CLAUDE_CONFIG_DIR", os.path.expanduser("~/.claude"))
    real = os.path.realpath
    # A program that finds its folder walks up to the root, so the folders above a readable one keep their metadata.
    above = {str(folder) for path in (real(trial), config + "/shell-snapshots") for folder in pathlib.Path(path).parents}
    (trial / "sandbox.sb").write_text(SANDBOX.format(
        trial=real(trial), home=os.path.expanduser("~"), config=config,
        above=" ".join(f'(literal "{folder}")' for folder in sorted(above))))
    # Claude Code hands this program each shell command as one argument. HOME and PATH are set here, not for Claude
    # Code itself, which needs the real home to find its sign-in.
    exports = " ".join(f"{k}={shell_quote(v)}" for k, v in {
        **{k: v for k, v in env.items() if k.startswith("GIT_")},
        "HOME": trial / "home", "TMPDIR": trial / "tmp", "TMPPREFIX": trial / "tmp/zsh", "LOG": trial / "log"}.items())
    # What a person's ~/.zshrc sets reaches every agent's shell, since Claude Code repeats its options there.
    options = "".join(f"-o {name} " for name in json.loads((environment / "environment.json").read_text()).get("zsh_options", []))
    shell = trial / "shell"
    shell.write_text(f"#!/bin/sh\nexport {exports}\nexport PATH={shell_quote(trial / 'bin')}:\"$PATH\"\n"
                     f"exec /usr/bin/sandbox-exec -f {shell_quote(trial / 'sandbox.sb')} /bin/zsh {options}-c \"$1\"\n")
    shell.chmod(0o755)
    return repo


def shell_quote(value):
    return "'" + str(value).replace("'", "'\\''") + "'"


RUNNING = set()


def stop_all(number, _):
    """Each trial is a process group of its own, which a signal to this program would leave behind."""
    for child in list(RUNNING):
        try:
            os.killpg(child.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
    os._exit(128 + number)


def one_trial(case, environment, template_root, trial, args, prompt_file):
    repo = prepare(case, environment, template_root, trial)
    system = pathlib.Path(args.system_prompt) if args.system_prompt else environment / "system-prompt.md"
    prompt = prompt_file.read_text().replace("{trial}", str(trial))
    appended = system.read_text().replace("{trial}", str(trial)) + REPLAYED
    (trial / "system-prompt.md").write_text(appended)
    # The shell is held by the sandbox; the file tools run inside Claude Code, so a hook holds them to the trial.
    # Hooks run through the sandboxed shell too, so the hook's program is a copy inside the trial.
    shutil.copy2(HERE / "guard.py", trial / "guard.py")
    guard = f"/usr/bin/python3 {shell_quote(trial / 'guard.py')} {shell_quote(trial)}"
    settings = {
        "permissions": {"deny": ["WebSearch", "WebFetch", "Agent", "Task", "RemoteTrigger", "PushNotification"]},
        "hooks": {"PreToolUse": [{"matcher": "Read|Edit|Write|NotebookEdit",
                                  "hooks": [{"type": "command", "command": guard}]}]}}
    keep = ("HOME", "USER", "LOGNAME", "LANG", "TERM", "SSL_CERT_FILE", "CLAUDE_CONFIG_DIR", "ANTHROPIC_API_KEY",
            "CLAUDE_CODE_OAUTH_TOKEN")
    env = {k: os.environ[k] for k in keep if k in os.environ}
    env.update(PATH=f"{trial / 'bin'}:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin",
               SHELL="/bin/zsh", CLAUDE_CODE_SHELL_PREFIX=str(trial / "shell"), CLAUDE_CODE_DISABLE_AUTO_MEMORY="1",
               TMPDIR=str(trial / "tmp"), ENABLE_CLAUDEAI_MCP_SERVERS="false")
    command = [shutil.which("claude") or "claude", "-p", prompt, "--model", args.model, "--effort", args.effort,
               "--append-system-prompt-file", str(trial / "system-prompt.md"), "--setting-sources", "project",
               "--settings", json.dumps(settings), "--strict-mcp-config", "--dangerously-skip-permissions",
               "--no-session-persistence", "--output-format", "stream-json", "--verbose",
               "--max-budget-usd", str(args.max_usd)]
    started = time.time()
    with open(trial / "transcript.jsonl", "w") as out, open(trial / "stderr.txt", "w") as err:
        child = subprocess.Popen(command, cwd=repo, env=env, stdin=subprocess.DEVNULL, stdout=out, stderr=err,
                                 start_new_session=True)
        RUNNING.add(child)
        try:
            child.wait(timeout=1200)
            ended = "finished"
        except subprocess.TimeoutExpired:
            ended = "timed out"
        finally:
            # The client's own background commands are in this group too, and nothing else is.
            try:
                os.killpg(child.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass
            child.wait()
            RUNNING.discard(child)
    (trial / "ended.json").write_text(json.dumps({"ended": ended, "seconds": round(time.time() - started)}))
    return judge(trial, case, prompt_file.name)


def judge(trial, case, prompt):
    """Reads one trial: every failure of failures.py that came up in it, and whether the case's work was done. A trial
    that Claude Code itself did not run to its end, as at a usage limit, has only the reason in `void`."""
    how = json.loads((trial / "ended.json").read_text())
    run = Run(trial, case.name, prompt)
    if run.void:
        return {"trial": trial.name, "void": run.void, "allowance": run.allowance}
    scope = {"Check": Check}
    exec(compile((case / "check.py").read_text(), str(case / "check.py"), "exec"), scope)
    undone = [f"{c.name} ({c.note})" for c in scope["check"](run) if not c.passed]
    seen = {name: watch(run) for name, watch in FAILURES.items()}
    return {"trial": trial.name, "case": case.name, "prompt": prompt, **how, "work_undone": undone,
            "failures": {name: notes for name, notes in seen.items() if notes is not None},
            "turns": run.turns, "usd": run.usd, "allowance": run.allowance}


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("cases", nargs="*", help="case names (default: all)")
    parser.add_argument("--env", default="current", help="a folder in environments/ (default: current)")
    parser.add_argument("-n", "--trials", type=int, default=1)
    parser.add_argument("--prompts", choices=["tuning", "held-out", "both"], default="tuning",
                        help="tuning: prompt.md, which changes are made against; held-out: held-out.md, the same "
                             "failure asked another way, which shows whether a change learned more than the wording")
    parser.add_argument("--model", default="claude-opus-5-6")
    parser.add_argument("--effort", default="xhigh", help="default: xhigh, which most real sessions had")
    parser.add_argument("--system-prompt", help="use this file in place of the environment's system-prompt.md")
    parser.add_argument("--jobs", type=int, default=3)
    parser.add_argument("--max-usd", type=float, default=4, help="stop a trial at this list price (default: 4)")
    parser.add_argument("--stop-at", type=int, default=70, metavar="PERCENT",
                        help="start no more trials once this much of the plan's five-hour allowance is used, since "
                             "whoever shares the sign-in needs the rest (default: 70)")
    parser.add_argument("--out", help="write the results here as JSON")
    parser.add_argument("--keep", action="store_true", help="keep the workspaces and transcripts and print where")
    parser.add_argument("--judge", metavar="FOLDER", action="append", type=pathlib.Path,
                        help="run nothing, and read the trials kept in this folder again, as after changing failures.py "
                             "or a check.py; give it once for each folder to read several rounds as one")
    args = parser.parse_args()
    signal.signal(signal.SIGINT, stop_all)
    signal.signal(signal.SIGTERM, stop_all)
    if args.judge:
        report([told(judge(trial.parent, HERE / "cases" / case, f"{kind}.md"))
                for folder in args.judge for trial in sorted(folder.glob("*/ended.json"))
                for case, kind in [re.fullmatch(r"(.+)-(prompt|held-out)-\d+", trial.parent.name).groups()]
                if not args.cases or case in args.cases], args)
        return
    environment = HERE / "environments" / args.env
    names = args.cases or sorted(p.name for p in (HERE / "cases").iterdir() if (p / "prompt.md").exists())
    work = pathlib.Path(tempfile.mkdtemp(prefix="agent eval ", dir=os.environ.get("AGENT_EVAL_WORK"))).resolve()
    kinds = {"tuning": ["prompt.md"], "held-out": ["held-out.md"], "both": ["prompt.md", "held-out.md"]}[args.prompts]
    rows = []
    try:
        template_root = template(work, environment)
        with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
            waiting = {}
            for number in range(1, args.trials + 1):
                for name in names:
                    for kind in kinds:
                        trial = work / f"{name}-{pathlib.Path(kind).stem}-{number}"
                        waiting[pool.submit(one_trial, HERE / "cases" / name, environment, template_root, trial, args,
                                            HERE / "cases" / name / kind)] = name
            for done in concurrent.futures.as_completed(waiting):
                if done.cancelled():
                    continue
                rows.append(told(done.result()))
                void, used = rows[-1].get("void"), rows[-1]["allowance"]
                why = ("Claude Code did not run that trial" if void else
                       f"{round(used * 100)}% of the plan's five-hour allowance is used, and --stop-at is {args.stop_at}"
                       if used is not None and used >= args.stop_at / 100 else None)
                left = why and sum(trial.cancel() for trial in waiting if not trial.cancelled())
                if left:
                    print(f"stopping: {why}; {left} trials were not run", flush=True)
    finally:
        if args.keep:
            print(f"kept: {work}")
        else:
            shutil.rmtree(work, ignore_errors=True)
    report(rows, args)


def told(row):
    if row.get("void"):
        print(f"void {row['trial']}: {row['void']}", flush=True)
        return row
    missed = [f"{name}: {notes[0]}" for name, notes in row["failures"].items() if notes]
    missed += [f"work: {undone}" for undone in row["work_undone"]]
    print(f"{'FAIL' if missed else 'pass'} {row['trial']} ({row['seconds']}s, {row['turns']} turns, ${row['usd']:.2f}) "
          f"{'; '.join(missed)}", flush=True)
    return row


def report(rows, args):
    rows = [r for r in rows if not r.get("void")]
    print()
    if not rows:
        return
    print(table(rows))
    if args.out:
        pathlib.Path(args.out).write_text(json.dumps(
            {"environment": args.env, "model": args.model, "effort": args.effort, "claude_code": sh("claude", "--version").strip(),
             "prompts": args.prompts, "score": score(rows),
             "failures": {name: {"right": right(rows, name), "came_up": len(up(rows, name))} for name in FAILURES}}, indent=1) + "\n")


def up(rows, name):
    """The trials in which a failure could happen."""
    return [r for r in rows if name in r["failures"]]


def right(rows, name):
    """How many of those did not have it, and did their work: leaving the work undone is no way to get it right."""
    return sum(not r["failures"][name] and not r["work_undone"] for r in up(rows, name))


def score(rows):
    """The mean over the failures of the share of trials that got each right, out of 100, however often each came up."""
    shares = [right(rows, name) / len(up(rows, name)) for name, watch in FAILURES.items() if watch.scored and up(rows, name)]
    return round(100 * sum(shares) / len(shares)) if shares else None


def table(rows):
    lines = ["| Failure | Came up in | Failed as in real use | Right |", "| --- | --- | --- | --- |"]
    for name, watch in FAILURES.items():
        came = up(rows, name)
        lines.append(f"| {watch.title} (`{name}`{'' if watch.scored else ', not scored'}) | {len(came)} | "
                     f"{sum(bool(r['failures'][name]) for r in came)} | {right(rows, name)} |")
    undone = sum(bool(r["work_undone"]) for r in rows)
    lines.append(f"\nScore: {score(rows)} of 100, over {len(rows)} trials, {undone} of which left work undone")
    return "\n".join(lines)


if __name__ == "__main__":
    main()
