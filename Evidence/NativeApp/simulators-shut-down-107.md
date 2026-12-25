# Simulators Shut Down 107

`Scripts/validate-local.sh` booted simulators and left them booted when it ended, and simulators booted by hand for one test run stayed up until the work they belonged to was over.
Each holds several gigabytes on a Mac with 24 GB, so the next build waited for memory that nothing was using.
Validation now shuts down each simulator it booted after its last test, and `Scripts/with-simulator.sh` does the same for any one command.

## What an idle simulator cost

The records of every heavy run on the project's Mac from 13 to 24 December 2026 were read on 24 December.
Runs there wait in a line until the memory they ask for is free.

- They waited 758 minutes while the Mac was awake, most of it for memory.
  About 172 of those minutes, in six pieces of work, ended when an idle simulator left over from the same work was shut down.
  In two of the six other runs were also ahead in the line, so the simulator was not shown to be the only cause there.
- The clearest case is this repository's own: `Scripts/validate-local.sh` ended with its simulator booted, and the next run of the same script waited 46.8 minutes, until that simulator was shut down.
- Three idle simulators shut down together took the Mac's free memory from 31% to 72% and its swap in use from 6,730 to 2,207 MB, which is about 4.7 GiB a simulator.

The simulators' own cost is a boot, 19 seconds through `Scripts/quiet-simulator.sh`, for each run that starts one.

## What changed

- `Scripts/simulators.sh` boots a simulator and remembers it only when it was shut down before, so one that somebody else booted is left as it is.
- `Scripts/validate-local.sh` shuts down each simulator it booted: the harness's before the app's is made ready, unless one simulator serves both, and the others after their last test, also when validation fails or is stopped.
  The look it changed is restored first.
  The billing simulator is still shut down before the Release builds even when it was booted before, since they need its memory (`Evidence/NativeApp/packages-part-margin-092.md`).
- `sh Scripts/with-simulator.sh <udid> <command>` boots one simulator for one command and shuts it down when the command ends, fails or is stopped.
  `AGENTS.md` asks for it in place of a simulator booted by hand.

On CI nothing is gained or lost, since each part's Mac ends with the part.

## What is given up

After a failure the simulator is no longer there to look at.
`Scripts/screen-tests.sh` keeps the result bundle and has read the simulator's log before it returns, and a simulator that was booted before the script stays booted, so booting it first is the way to keep it.

## What was tested

`Scripts/Tests/test_validate_local.py` and `Scripts/Tests/test_with_simulator.py` run the scripts with a stand-in for `simctl`, and hold which simulator is shut down, when, and that one booted before stays.
They cover a failing part and a command stopped by an interrupt, a termination and a hang-up.
The scripts were broken eight ways, one at a time, and the tests failed each time.
