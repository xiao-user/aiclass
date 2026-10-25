"""Exercise independent generated files and real subprocess exit codes."""

import contextlib
import io
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from check_generated import check


class GeneratedCheckTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.addCleanup(self.folder.cleanup)
        self.project = Path(self.folder.name)
        (self.project / "lib/l10n/generated").mkdir(parents=True)
        (self.project / "lib/model.g.dart").write_text("original")

    def run_code(self, code):
        with contextlib.redirect_stderr(io.StringIO()):
            return check(self.project, [[sys.executable, "-c", code]])

    def test_unchanged_dirty_input_is_allowed(self):
        self.assertEqual(self.run_code("pass"), 0)

    def test_changed_generated_file_fails(self):
        self.assertEqual(
            self.run_code(
                "from pathlib import Path; Path('lib/model.g.dart').write_text('stale fixed')"
            ),
            1,
        )

    def test_new_and_deleted_generated_files_fail(self):
        for code in [
            "Path('lib/new.freezed.dart').write_text('new')",
            "Path('lib/model.g.dart').unlink()",
        ]:
            with self.subTest(code=code):
                self.assertEqual(self.run_code("from pathlib import Path; " + code), 1)

    def test_new_localization_file_fails(self):
        self.assertEqual(
            self.run_code(
                "from pathlib import Path; Path('lib/l10n/generated/new.dart').write_text('new')"
            ),
            1,
        )

    def test_non_generated_source_is_not_mistaken_for_output(self):
        self.assertEqual(
            self.run_code("from pathlib import Path; Path('lib/page.dart').write_text('source')"), 0
        )

    def test_generator_failure_is_not_hidden(self):
        self.assertEqual(self.run_code("import sys; sys.exit(7)"), 7)

    def test_make_catches_localization_changed_during_dependency_preparation(self):
        repo = Path(__file__).resolve().parents[2]
        tooling = self.project / "tools/ci"
        tooling.mkdir(parents=True)
        shutil.copyfile(repo / "tools/ci/check_generated.py", tooling / "check_generated.py")
        generated = self.project / "apps/pad/lib/l10n/generated"
        generated.mkdir(parents=True)
        output = generated / "zh.dart"
        output.write_text("old localization")
        flutter = self.project / "flutter-fixture"
        flutter.write_text(
            "#!/usr/bin/env python3\n"
            "import sys\n"
            "from pathlib import Path\n"
            "if sys.argv[1:] == ['--version', '--machine']:\n"
            '    print(\'{"frameworkVersion": "3.47.5"}\')\n'
            "elif sys.argv[1:3] == ['pub', 'get']:\n"
            "    Path('lib/l10n/generated/zh.dart').write_text('new localization')\n"
        )
        flutter.chmod(0o700)
        result = subprocess.run(
            [
                "make",
                "-s",
                "-f",
                str(repo / "Makefile"),
                "ci-generated",
                "FLUTTER=" + str(flutter),
                "DART=" + str(flutter),
                "PYTHON=" + sys.executable,
            ],
            cwd=self.project,
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(output.read_text(), "new localization")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("lib/l10n/generated/zh.dart", result.stderr)


if __name__ == "__main__":
    unittest.main()
