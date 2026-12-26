"""Claude Code calls this before each file tool of a trial: a path outside the trial's folder is not there."""
import json
import os
import sys

given = json.load(sys.stdin)["tool_input"]
path = os.path.realpath(given.get("file_path") or given.get("notebook_path") or "")
if not (path + os.sep).startswith(os.path.realpath(sys.argv[1]) + os.sep):
    print(f"{path} is outside this project.", file=sys.stderr)
    sys.exit(2)
