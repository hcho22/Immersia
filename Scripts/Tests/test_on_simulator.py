"""Scripts/on-simulator.sh: a run gets a simulator only once its turn has come, and leaves none behind.

Sessions booted their simulator first and queued behind it for over an hour, and a clean-up kept simctl's
"No runtime specified" warning as part of the simulator's id (Evals/AgentTooling, idle-simulator).
"""
import os
import subprocess
import time
import unittest

from support import Sandbox

SIMCTL = r'''#!/bin/sh
echo "$*" >> "$STUB_STATE/simctl"
case "$2" in create) echo "No runtime specified, using 'iOS 26.5'" >&2; echo 11111111-2222-3333-4444-555555555555 ;; esac
'''
MADE = "11111111-2222-3333-4444-555555555555"


class OnSimulatorTests(unittest.TestCase):
    def setUp(self):
        self.sandbox = Sandbox(self)
        self.sandbox.install(os.path.join(self.sandbox.tools, "xcrun"), SIMCTL)
        self.sandbox.record_instead("quiet-simulator.sh")

    def last_calls(self):
        return self.sandbox.calls("simctl")[-2:]

    def test_the_command_gets_the_bare_id_after_the_simulator_is_quiet_and_its_status_is_the_scripts(self):
        result = self.sandbox.run(["sh", "Scripts/on-simulator.sh", "iPhone 17", "sh", "-c",
                                   'echo "ran on $SIMULATOR_UDID" >> "$STUB_STATE/commands"; exit 7'], "")
        self.assertEqual(result.returncode, 7, result.stderr)
        self.assertEqual(self.sandbox.calls("commands"), [f"quiet-simulator.sh {MADE}", f"ran on {MADE}"])
        self.assertEqual(self.last_calls(), [f"simctl shutdown {MADE}", f"simctl delete {MADE}"])

    def test_stopping_it_stops_the_command_and_still_deletes_the_simulator(self):
        environment = {**os.environ, "PATH": self.sandbox.tools + os.pathsep + os.environ["PATH"], "STUB_STATE": self.sandbox.state}
        command = 'trap \'echo stopped >> "$STUB_STATE/simctl"; exit\' TERM; touch "$STUB_STATE/started"; for i in $(seq 200); do sleep 0.05; done'
        script = subprocess.Popen(["sh", "Scripts/on-simulator.sh", "iPhone 17", "sh", "-c", command],
                                  cwd=self.sandbox.tree, env=environment, stderr=subprocess.DEVNULL)
        self.addCleanup(script.kill)
        while not os.path.exists(os.path.join(self.sandbox.state, "started")):
            self.assertIsNone(script.poll())
            time.sleep(0.02)
        script.terminate()
        self.assertEqual(script.wait(timeout=20), 143)
        self.assertEqual(self.sandbox.calls("simctl")[-3:], ["stopped", f"simctl shutdown {MADE}", f"simctl delete {MADE}"])


if __name__ == "__main__":
    unittest.main()
