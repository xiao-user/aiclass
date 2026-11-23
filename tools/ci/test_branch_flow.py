"""每个任务一个分支：dev / main 上的提交和推送被钩子挡住；make land 按改动跑检查，推送任务分支并开合并请求。"""

import os
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
HOOKS = REPO / ".githooks"
LAND = REPO / "tools" / "land.sh"
TARGETS = (
    "check-gateway check-board check-protocol ci-pad ci-generated ci-ink ci-tooling lint-tools"
)
STUB_MAKEFILE = f'{TARGETS}:\n\t@echo $@ >> "$(RAN)"\n\t@test "$@" != "$(FAIL)"\n'
RECORD_PUSH_OPTIONS = (
    "#!/bin/sh\nenv | grep '^GIT_PUSH_OPTION_[0-9]' | cut -d= -f2- > push-options.txt\n"
)
MERGE_REQUEST = {
    "merge_request.create",
    "merge_request.target=dev",
    "merge_request.remove_source_branch",
}


class BranchFlowTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        self.remote = root / "remote.git"
        self.work = root / "work"
        self.ran = root / "ran.txt"
        inherited = {
            key: value
            for key, value in os.environ.items()
            if not key.startswith(("GIT_", "MAKE", "MFLAGS"))
        }
        self.env = {
            **inherited,
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
            "GIT_AUTHOR_NAME": "test",
            "GIT_AUTHOR_EMAIL": "test@example.com",
            "GIT_COMMITTER_NAME": "test",
            "GIT_COMMITTER_EMAIL": "test@example.com",
            "RAN": str(self.ran),
        }
        self.git("init", "--quiet", "--bare", str(self.remote), cwd=root)
        self.git("config", "receive.advertisePushOptions", "true", cwd=self.remote)
        hook = self.remote / "hooks" / "pre-receive"
        hook.write_text(RECORD_PUSH_OPTIONS)
        hook.chmod(0o755)
        self.git("init", "--quiet", "-b", "dev", str(self.work), cwd=root)
        for path, text in {
            "Makefile": STUB_MAKEFILE,
            "docs/notes.md": "notes\n",
            "services/ai-gateway/app.py": "x = 1\n",
            "apps/board/app.ts": "export {}\n",
        }.items():
            self.write(path, text)
        self.git("add", ".")
        self.git("commit", "--quiet", "-m", "start")
        self.git("remote", "add", "origin", str(self.remote))
        self.git("push", "--quiet", "origin", "dev")
        self.git("config", "core.hooksPath", str(HOOKS))
        self.start = self.git("rev-parse", "HEAD").stdout.strip()

    def git(self, *args, cwd=None, check=True):
        result = subprocess.run(
            ["git", *args],
            cwd=cwd or self.work,
            env=self.env,
            capture_output=True,
            text=True,
            check=False,
        )
        if check and result.returncode:
            self.fail(f"git {' '.join(args)}: {result.stderr}")
        return result

    def write(self, path, text):
        file = self.work / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(text)

    def commit(self, path, text, *flags):
        self.write(path, text)
        self.git("add", path)
        return self.git("commit", "--quiet", "-m", f"change {path}", *flags, check=False)

    def land(self, **env):
        return subprocess.run(
            ["sh", str(LAND)],
            cwd=self.work,
            env={**self.env, **env},
            capture_output=True,
            text=True,
            check=False,
        )

    def remote_branches(self):
        refs = self.git("for-each-ref", "--format=%(refname:short)", "refs/heads", cwd=self.remote)
        return sorted(refs.stdout.split())

    def checks_ran(self):
        return sorted(self.ran.read_text().split()) if self.ran.exists() else []

    def push_options(self):
        return set((self.remote / "push-options.txt").read_text().splitlines())

    def test_commits_on_dev_and_main_are_refused(self):
        for branch in ("dev", "main"):
            with self.subTest(branch=branch):
                self.git("switch", "--quiet", "-C", branch)
                result = self.commit("docs/notes.md", f"on {branch}\n")
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("git switch -c task/", result.stderr)
        self.assertEqual(self.git("rev-parse", "HEAD").stdout.strip(), self.start)

    def test_commits_on_a_task_branch_or_a_detached_head_go_through(self):
        self.git("switch", "--quiet", "-c", "task/notes")
        self.assertEqual(self.commit("docs/notes.md", "task\n").returncode, 0)
        self.git("switch", "--quiet", "--detach")
        self.assertEqual(self.commit("docs/notes.md", "detached\n").returncode, 0)

    def test_pushes_to_dev_or_main_are_refused_and_task_branches_go_through(self):
        self.commit("docs/notes.md", "more\n", "--no-verify")
        for refspec in ("HEAD:refs/heads/dev", "HEAD:refs/heads/main", ":refs/heads/dev"):
            with self.subTest(refspec=refspec):
                result = self.git("push", "origin", refspec, check=False)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("make land", result.stderr)
        self.git("push", "--quiet", "origin", "HEAD:refs/heads/task/notes")
        self.assertEqual(self.remote_branches(), ["dev", "task/notes"])
        self.assertEqual(self.git("rev-parse", "dev", cwd=self.remote).stdout.strip(), self.start)

    def test_land_runs_the_checks_for_what_changed_and_opens_a_merge_request(self):
        self.git("switch", "--quiet", "-c", "task/gateway")
        self.commit("services/ai-gateway/app.py", "x = 2\n")
        self.commit("docs/notes.md", "why\n")

        result = self.land()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.checks_ran(), ["check-gateway"])
        self.assertIn("task/gateway", self.remote_branches())
        self.assertEqual(self.push_options(), MERGE_REQUEST)
        upstream = self.git("rev-parse", "--abbrev-ref", "@{upstream}").stdout.strip()
        self.assertEqual(upstream, "origin/task/gateway")

    def test_each_part_of_the_repository_picks_its_own_checks(self):
        self.git("switch", "--quiet", "-c", "task/protocol")
        self.commit("packages/classroom-protocol/schema.yaml", "v: 2\n")
        self.commit("tools/ci/check.py", "pass\n")

        self.assertEqual(self.land().returncode, 0)

        self.assertEqual(
            self.checks_ran(),
            ["check-board", "check-protocol", "ci-pad", "ci-tooling", "lint-tools"],
        )

    def test_land_without_code_changes_pushes_without_checks(self):
        self.git("switch", "--quiet", "-c", "task/docs")
        self.commit("docs/notes.md", "docs only\n")

        result = self.land()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.checks_ran(), [])
        self.assertIn("task/docs", self.remote_branches())

    def test_a_failing_check_pushes_nothing(self):
        self.git("switch", "--quiet", "-c", "task/board")
        self.commit("apps/board/app.ts", "export const a = 1\n")

        result = self.land(FAIL="check-board")

        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.checks_ran(), ["check-board"])
        self.assertNotIn("task/board", self.remote_branches())

    def test_land_refuses_to_run_on_dev(self):
        result = self.land()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("git switch -c task/", result.stderr)

    def test_land_refuses_uncommitted_changes(self):
        self.git("switch", "--quiet", "-c", "task/notes")
        self.commit("docs/notes.md", "committed\n")
        self.write("docs/notes.md", "not yet\n")

        result = self.land()

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("没提交", result.stderr)
        self.assertNotIn("task/notes", self.remote_branches())

    def test_land_refuses_a_branch_without_the_latest_dev(self):
        self.git("switch", "--quiet", "-c", "task/notes")
        self.commit("docs/notes.md", "mine\n")
        self.git("switch", "--quiet", "-c", "elsewhere", self.start)
        self.commit("apps/board/app.ts", "export const b = 2\n")
        self.git("push", "--quiet", "--no-verify", "origin", "HEAD:refs/heads/dev")
        self.git("switch", "--quiet", "task/notes")

        result = self.land()

        self.assertNotEqual(result.returncode, 0)
        self.assertIn("git rebase origin/dev", result.stderr)
        self.assertEqual(self.checks_ran(), [])


BARE_VARIABLE_BEFORE_NON_ASCII = re.compile(r"\$[A-Za-z_][A-Za-z0-9_]*(?=[^\x00-\x7f])")


class ShellScriptTest(unittest.TestCase):
    """macOS 的 bash 3.2 在 UTF-8 下把 `$branch：` 的全角标点读进变量名，提示变成乱码；要写 `${branch}：`。"""

    def test_the_rule_catches_a_bare_variable_before_chinese_text(self):
        self.assertTrue(BARE_VARIABLE_BEFORE_NON_ASCII.search('echo "提交到 $branch：不行"'))
        self.assertFalse(BARE_VARIABLE_BEFORE_NON_ASCII.search('echo "提交到 ${branch}：不行"'))
        self.assertFalse(BARE_VARIABLE_BEFORE_NON_ASCII.search('echo "$branch 不行"'))

    def test_shell_scripts_brace_variables_before_chinese_text(self):
        scripts = [*HOOKS.iterdir(), *(REPO / "tools").glob("*.sh")]
        self.assertIn(LAND, scripts)
        for script in scripts:
            for number, line in enumerate(script.read_text().splitlines(), 1):
                with self.subTest(script=script.name, line=number):
                    self.assertIsNone(BARE_VARIABLE_BEFORE_NON_ASCII.search(line), line)


if __name__ == "__main__":
    unittest.main()
