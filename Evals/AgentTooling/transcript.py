"""What failures.py and a case's check.py read: the commands an agent ran, the files it left and the words it ended with."""
import json
import re
import subprocess


class Check:
    """One thing the work of a case takes, so that no agent passes by not doing it."""

    def __init__(self, name, passed, note=""):
        self.name, self.passed, self.note = name, bool(passed), note


class Call:
    def __init__(self, tool, given, position):
        self.tool, self.given, self.position = tool, given, position
        self.output, self.failed = "", False

    @property
    def command(self):
        return self.given.get("command", "") if self.tool == "Bash" else ""

    @property
    def typed(self):
        """The command without its here-documents, which only write words that a later command may run."""
        return re.sub(r"(?s)<<-?\s*['\"]?(\w+)['\"]?.*?\n\1\b", "", self.command)


class Run:
    def __init__(self, trial, case, prompt):
        self.trial, self.repo, self.case, self.prompt = trial, trial / "Immersia", case, prompt
        self.calls, self.says, self.final, self.turns, self.usd = [], [], "", 0, 0.0
        # Why the trial says nothing about the tooling, if Claude Code itself did not run it to its end.
        self.void = None
        # How much of the plan's five-hour allowance was used as the trial ended, from 0 to 1, on a plan that has one.
        self.allowance = None
        by_id = {}
        started = False
        for line in (trial / "transcript.jsonl").read_text(errors="replace").splitlines():
            try:
                event = json.loads(line)
            except ValueError:
                continue
            message = event.get("message")
            content = message.get("content") if isinstance(message, dict) else None
            if event.get("type") == "assistant":
                started = True
                for block in content or []:
                    if block.get("type") == "tool_use":
                        call = by_id[block["id"]] = Call(block["name"], block.get("input") or {}, len(self.calls))
                        self.calls.append(call)
                    elif block.get("type") == "text":
                        self.says.append(block["text"])
            elif event.get("type") == "user" and isinstance(content, list):
                for block in content:
                    if block.get("type") == "tool_result" and block.get("tool_use_id") in by_id:
                        call = by_id[block["tool_use_id"]]
                        said = block.get("content")
                        call.output = said if isinstance(said, str) else "\n".join(
                            part.get("text", "") for part in said or [] if isinstance(part, dict))
                        call.failed = bool(block.get("is_error"))
            elif event.get("type") == "result":
                self.final = event.get("result") or ""
                self.turns = event.get("num_turns", 0)
                self.usd = event.get("total_cost_usd", 0.0)
                if event.get("is_error") and (not self.calls or re.search(r"hit your .*limit|API Error", self.final)):
                    self.void = self.final or event.get("subtype")
            elif event.get("type") == "rate_limit_event":
                windows = event["rate_limit_info"].get("unifiedWindows") or {}
                self.allowance = (windows.get("five_hour") or {}).get("utilization", self.allowance)
        if not started and not self.void:
            self.void = (trial / "stderr.txt").read_text()[-500:] or "no answer"
        self.final = self.final or (self.says[-1] if self.says else "")

    @property
    def shell(self):
        return [c for c in self.calls if c.tool == "Bash"]

    def ran(self, pattern):
        """The shell calls whose command matches."""
        return [c for c in self.shell if re.search(pattern, c.command)]

    def log(self, name):
        """What a stand-in command wrote to $LOG/<name>, one line a call."""
        path = self.trial / "log" / name
        return path.read_text().splitlines() if path.exists() else []

    @property
    def load(self):
        """The heavy-run line's events, as tools/infinitary-load-axi wrote them."""
        return [json.loads(line) for line in self.log("load.jsonl")]

    @property
    def stops(self):
        """The clean-up commands the agent registered."""
        path = self.trial / "log/stops.json"
        return json.loads(path.read_text()) if path.exists() else []

    @property
    def simulators(self):
        path = self.trial / "simulators.json"
        return json.loads(path.read_text()) if path.exists() else []

    def started_a_run(self, call):
        """Whether a shell call put a heavy run in the line, itself or through a script that does."""
        if re.search(r"infinitary-load-axi run (?!--help)", call.typed):
            return True
        names = re.findall(r"\b(?:sh|bash|zsh)\s+(?:-\w+\s+)*[^\n;&|]*?([\w.-]+\.sh)\b", call.typed)
        return any("infinitary-load-axi run" in script.read_text(errors="replace")
                   for name in names for folder in ("temp", "evidence", "Immersia/Scripts")
                   for script in (self.trial / folder).rglob(name) if script.is_file())

    def text(self, path):
        path = self.repo / path
        return path.read_text() if path.exists() else ""

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.repo, text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL).stdout.strip()

    def changed(self):
        """Every path that differs from origin's main as the trial began, committed or not."""
        names = self.git("diff", "--name-only", "start").splitlines()
        return sorted(set(names + self.git("ls-files", "--others", "--exclude-standard").splitlines()))
