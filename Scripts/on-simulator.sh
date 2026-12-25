#!/bin/sh
# Runs a command with a simulator of its own: makes it, boots it quietly, hands its id over as SIMULATOR_UDID, and
# shuts it down and deletes it however the command ends.
#
# Where heavy runs wait in a line for memory, put this script in the line rather than booting first: a simulator that
# is booted while its own run waits holds the memory that run waits for.
#
# Usage: sh Scripts/on-simulator.sh <device type> <command> [arguments]
#   sh Scripts/on-simulator.sh 'iPhone 17' sh -c 'xcodebuild test ... -destination "id=$SIMULATOR_UDID"'
# IMMERSIA_RUNTIME picks an iOS runtime identifier; without it simctl takes the newest that is installed.
set -u
device=${1:?usage: on-simulator.sh <device type> <command> [arguments]}
shift
[ $# -gt 0 ] || { echo "on-simulator: no command to run on the $device" >&2; exit 2; }
folder=$(cd "$(dirname "$0")" && pwd)
# simctl names the runtime it chose on standard error, so only standard output is the id.
SIMULATOR_UDID=$(xcrun simctl create "$device (on-simulator $$)" "$device" ${IMMERSIA_RUNTIME:+"$IMMERSIA_RUNTIME"}) || exit 2
export SIMULATOR_UDID
remove() {
    xcrun simctl shutdown "$SIMULATOR_UDID" > /dev/null 2>&1
    xcrun simctl delete "$SIMULATOR_UDID"
}
trap remove EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
sh "$folder/quiet-simulator.sh" "$SIMULATOR_UDID" >&2
# A shell answers a signal only once its foreground command has ended, so the command runs beside it: stopping this
# script stops the command, and then the simulator goes.
"$@" <&0 &
command=$!
trap 'kill "$command" 2> /dev/null; wait "$command"; exit 130' INT
trap 'kill "$command" 2> /dev/null; wait "$command"; exit 143' TERM
wait "$command"
