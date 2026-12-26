# shellcheck shell=sh
# Boots simulators for the script that sources this file from the repository's root, and remembers which ones it
# booted, so that they are shut down when their tests end. A simulator left booted holds about 5 GB on a Mac here,
# and the next build then waits for that memory (Evidence/NativeApp/simulators-shut-down-107.md). One that was
# already booted belongs to whoever booted it and is left as it is.
booted_here=""
boot_simulator() {
    if xcrun simctl list devices | grep -F "($1)" | grep -q "(Shutdown)"; then
        booted_here="$booted_here$1 "
    fi
    sh Scripts/quiet-simulator.sh "$1"
}
shut_down_simulator() {
    others=""
    for simulator in $booted_here; do
        [ "$simulator" = "$1" ] || others="$others$simulator "
    done
    booted_here=$others
    xcrun simctl shutdown "$1" || echo "simulators: could not shut down $1"
}
shut_down_booted_here() {
    while [ -n "$booted_here" ]; do
        shut_down_simulator "${booted_here%% *}"
    done
}
