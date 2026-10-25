"""Check Make's real failure propagation, not a reimplementation of its rule."""

import json
import subprocess
import tempfile
import unittest
from pathlib import Path


class ToolchainTest(unittest.TestCase):
    def run_flutter(self, version, exit_code):
        with tempfile.TemporaryDirectory() as folder:
            tool = Path(folder) / "flutter-fixture"
            tool.write_text(
                "#!/bin/sh\n"
                + "echo '"
                + json.dumps({"frameworkVersion": version})
                + "'\n"
                + "exit "
                + str(exit_code)
                + "\n"
            )
            tool.chmod(0o700)
            return subprocess.run(
                ["make", "-s", "ci-toolchain", "FLUTTER=" + str(tool)],
                cwd=Path(__file__).resolve().parents[2],
                capture_output=True,
                check=False,
            ).returncode

    def test_expected_version_succeeds(self):
        self.assertEqual(self.run_flutter("3.47.5", 0), 0)

    def test_wrong_version_fails(self):
        self.assertNotEqual(self.run_flutter("3.47.4", 0), 0)

    def test_valid_json_does_not_hide_tool_failure(self):
        self.assertNotEqual(self.run_flutter("3.47.5", 7), 0)


if __name__ == "__main__":
    unittest.main()
