"""Scripts/with-simulator.sh: a simulator is booted for one command and shut down with it.

The intent: agents' work on this repository uses less memory (the captain, 2026-12-24), so no simulator stays booted
between runs (Evidence/NativeApp/simulators-shut-down-107.md).
"""
import os
import signal
import subprocess
import time
import unittest

from support import Sandbox


class WithSimulatorTests(unittest.TestCase):
    def setUp(self):
        self.sandbox = Sandbox(self)
        self.sandbox.record_instead("quiet-simulator.sh")

    def run_with(self, *arguments, **states):
        return self.sandbox.run(["sh", "Scripts/with-simulator.sh", *arguments], "", environment=states)

    def shutdowns(self):
        return [call for call in self.sandbox.calls("tool-calls") if "shutdown" in call]

    def test_the_command_runs_on_a_quiet_simulator_that_is_then_shut_down(self):
        command = 'echo "command $1" >> "$STUB_STATE/commands"; grep -c shutdown "$STUB_STATE/tool-calls"; exit 7'
        result = self.run_with("SIM", "sh", "-c", command, "-", "one argument", STUB_SHUTDOWN="OTHER SIM")
        self.assertEqual(result.returncode, 7, "its status is the command's")
        self.assertEqual(self.sandbox.calls("commands"), ["quiet-simulator.sh SIM", "command one argument"])
        self.assertEqual(result.stdout, "0\n", "not shut down while the command runs")
        self.assertEqual(self.shutdowns(), ["xcrun simctl shutdown SIM"])

    def test_a_simulator_that_was_booted_before_stays_booted(self):
        result = self.run_with("SIM", "true", STUB_BOOTED="SIM", STUB_SHUTDOWN="OTHER")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.shutdowns(), [])

    def test_a_command_that_is_stopped_leaves_no_simulator_booted(self):
        for name in ("SIGINT", "SIGTERM", "SIGHUP"):
            with self.subTest(name):
                started = self.sandbox.path("state", "started-" + name)
                before = len(self.shutdowns())
                process = subprocess.Popen(
                    ["sh", "Scripts/with-simulator.sh", "SIM", "sh", "-c", 'touch "$0"; exec sleep 30', started],
                    cwd=self.sandbox.tree, start_new_session=True,
                    # A shell starts its background commands with the interrupt ignored, and a child inherits that.
                    preexec_fn=lambda: signal.signal(signal.SIGINT, signal.SIG_DFL),
                    env=dict(os.environ, PATH=self.sandbox.tools + os.pathsep + os.environ["PATH"], STUB_FIXTURE="",
                             STUB_STATE=self.sandbox.state, STUB_SHUTDOWN="SIM"))
                deadline = time.monotonic() + 20
                while not os.path.exists(started) and time.monotonic() < deadline:
                    time.sleep(0.02)
                # As Ctrl-C and a cancelled run do, to the command and the script together.
                os.killpg(process.pid, getattr(signal, name))
                self.assertNotEqual(process.wait(timeout=20), 0)
                self.assertEqual(self.shutdowns()[before:], ["xcrun simctl shutdown SIM"])

    def test_it_asks_for_a_command(self):
        result = self.run_with("SIM")
        self.assertEqual(result.returncode, 2)
        self.assertIn("usage: with-simulator.sh <udid> <command>", result.stderr)
        self.assertEqual(self.sandbox.calls("tool-calls"), [])


if __name__ == "__main__":
    unittest.main()
