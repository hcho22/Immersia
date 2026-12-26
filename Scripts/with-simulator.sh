#!/bin/sh
# Runs a command from the repository's root with a simulator booted, and shuts the simulator down as soon as the command
# ends, fails or is stopped, unless it was booted before. Its exit status is the command's. Use it for every run that
# needs a simulator, so that none stays booted between runs or while a run waits for memory
# (Evidence/NativeApp/simulators-shut-down-107.md).
#
# Usage: sh Scripts/with-simulator.sh <udid> <command> [arguments]
set -eu
if [ "$#" -lt 2 ]; then
    echo "usage: with-simulator.sh <udid> <command> [arguments]" >&2
    exit 2
fi
cd "$(dirname "$0")/.."
. Scripts/simulators.sh
# macOS's sh runs this trap on an interrupt, a hang-up and a termination too.
trap shut_down_booted_here EXIT
boot_simulator "$1"
shift
"$@"
