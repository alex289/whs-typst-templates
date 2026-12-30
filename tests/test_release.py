import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
REPOSITORY = "https://github.com/example/templates"


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.repo = self.root / "templates repo"
        self.log = self.root / "gh.log"
        bin_dir = self.root / "bin"
        bin_dir.mkdir()
        self.env = {
            **os.environ,
            "PATH": f"{bin_dir}{os.pathsep}{os.environ['PATH']}",
            "GIT_CONFIG_GLOBAL": os.devnull,
            "GIT_CONFIG_NOSYSTEM": "1",
            "RELEASE_TEST_LOG": str(self.log),
            "RELEASE_TEST_TYPST_STATUS": "0",
            "RELEASE_TEST_PENDING": "",
            "RELEASE_TEST_HTTP_STATUS": "200",
        }
        # Log the arguments and notes, and require the PDF to exist.
        self.write_executable(
            bin_dir / "gh",
            '#!/bin/bash\nset -e\ntest -f "$4"\n'
            '{ printf "%s\\n" "$*"; cat "${!#}"; } >> "$RELEASE_TEST_LOG"\n',
        )
        self.write_executable(
            bin_dir / "typst",
            '#!/bin/bash\necho PDF > "${!#}"\nexit "$RELEASE_TEST_TYPST_STATUS"\n',
        )
        # Answer 404 for the pending package and the configured status otherwise.
        self.write_executable(
            bin_dir / "curl",
            '#!/bin/bash\nif [ "${!#}" = "https://packages.typst.org/preview/$RELEASE_TEST_PENDING.tar.gz" ]\n'
            'then printf 404; else printf "$RELEASE_TEST_HTTP_STATUS"; fi\n',
        )
        shutil.copytree(SCRIPTS, self.repo / "scripts")
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.name", "Release test")
        self.git("config", "user.email", "release@example.com")
        self.set_version("thesis", "0.1.0")
        self.set_version("assignment", "0.1.0")
        self.commit("feat: Initial commit")

    def git(self, *args):
        return subprocess.run(
            ["git", "-C", str(self.repo), *args], env=self.env,
            text=True, capture_output=True, check=True,
        ).stdout.strip()

    def commit(self, message):
        self.git("add", ".")
        self.git("commit", "-qm", message)

    @staticmethod
    def write_executable(path, content):
        path.write_text(content)
        path.chmod(0o755)

    def set_version(self, template, version):
        path = self.repo / "templates" / template
        (path / "example").mkdir(parents=True, exist_ok=True)
        (path / "typst.toml").write_text(
            f'[package]\nname = "modern-whs-{template}"\nversion = "{version}"\n'
            f'repository = "{REPOSITORY}"\n'
        )
        (path / "example/main.typ").write_text(
            f'#import "@preview/modern-whs-{template}:{version}": *\n'
        )

    def change(self, template, message):
        with (self.repo / "templates" / template / "lib.typ").open("a") as file:
            file.write(f"// {message}\n")
        self.commit(message)

    def release(self, success=True):
        """Run the script and return what it passed to gh."""
        self.log.unlink(missing_ok=True)
        result = subprocess.run(
            ["bash", str(self.repo / "scripts/release.sh")], cwd=self.root,
            env=self.env, text=True, capture_output=True, timeout=15,
        )
        self.assertEqual(result.returncode == 0, success, result.stdout + result.stderr)
        return self.log.read_text() if self.log.exists() else ""

    def test_untagged_templates_get_separate_releases(self):
        log = self.release()
        head = self.git("rev-parse", "HEAD")
        for template in ("thesis", "assignment"):
            self.assertIn(f"release create {template}-v0.1.0 ", log)
            self.assertIn(f"--target {head} --title modern-whs-{template} 0.1.0 ", log)
        self.assertEqual(log.count("Initial release."), 2)

    def test_tagged_versions_are_skipped(self):
        self.git("tag", "thesis-v0.1.0")
        self.git("tag", "assignment-v0.1.0")
        self.change("thesis", "feat: Not released yet")
        self.assertEqual(self.release(success=False), "")

    def test_version_pending_on_universe_is_skipped(self):
        self.env["RELEASE_TEST_PENDING"] = "modern-whs-thesis-0.1.0"
        log = self.release()
        self.assertEqual(log.count("release create"), 1)
        self.assertIn("release create assignment-v0.1.0 ", log)

    def test_universe_error_creates_no_release(self):
        self.env["RELEASE_TEST_HTTP_STATUS"] = "503"
        self.assertEqual(self.release(success=False), "")

    def test_only_bumped_template_is_released_with_its_own_changes(self):
        self.git("tag", "thesis-v0.1.0")
        self.git("tag", "assignment-v0.1.0")
        self.change("thesis", "feat: Thesis change")
        self.change("assignment", "feat: Assignment change")
        self.set_version("thesis", "0.1.1")
        self.commit("chore: bump modern-whs-thesis:0.1.1")
        log = self.release()
        self.assertEqual(log.count("release create"), 1)
        self.assertIn("release create thesis-v0.1.1 ", log)
        self.assertIn("- feat: Thesis change (", log)
        self.assertNotIn("Assignment change", log)
        self.assertNotIn("chore: bump", log)
        self.assertIn(f"{REPOSITORY}/compare/thesis-v0.1.0...thesis-v0.1.1", log)

    def test_failed_build_creates_no_release(self):
        self.env["RELEASE_TEST_TYPST_STATUS"] = "1"
        self.assertEqual(self.release(success=False), "")


if __name__ == "__main__":
    unittest.main()
