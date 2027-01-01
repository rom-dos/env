from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


IS_MACOS = sys.platform == "darwin"
REPO = Path(__file__).resolve().parent

# Directories linked file by file rather than as a whole.
PER_FILE_DIRS = (".local/bin", ".config/zsh", ".config/opencode")

MACOS_ONLY_LINKS = {
    ".config/ghostty": ".config/ghostty",
    ".config/rex": ".config/rex",
    ".aerospace.toml": ".aerospace.toml",
    ".gitconfig.os": ".gitconfig.darwin",
}


def run_install(repo: Path, home: Path, cwd: Path | None = None):
    env = os.environ.copy()
    env["HOME"] = str(home)
    return subprocess.run(
        ["bash", str(repo / "install.sh"), "--links-only"],
        check=True,
        cwd=cwd,
        env=env,
        capture_output=True,
        text=True,
    )


class InstallTestCase(unittest.TestCase):
    def setUp(self) -> None:
        temp_dir = tempfile.TemporaryDirectory()
        self.addCleanup(temp_dir.cleanup)
        self.temp = Path(temp_dir.name)
        self.home = self.temp / "home"
        self.home.mkdir()

    def assert_linked(self, target: str, source: str | None = None, repo=REPO):
        path = self.home / target
        self.assertTrue(path.is_symlink(), f"{path} is not a symlink")
        self.assertEqual(path.resolve(), repo / "home" / (source or target))

    def assert_installed(self, repo: Path = REPO) -> None:
        for target in (
            ".config/nvim",
            ".config/starship.toml",
            ".zshenv",
            ".zprofile",
            ".gitconfig",
            ".gitignore_global",
        ):
            with self.subTest(target=target):
                self.assert_linked(target, repo=repo)

        for directory, files in (
            (".local/bin", ("clip", "gcm")),
            (".config/zsh", (".zprofile", ".zshrc", ".zshrc-aliases", ".zshrc-functions")),
            (".config/opencode", ("opencode.jsonc", "plugins/initialize-session.ts")),
        ):
            with self.subTest(directory=directory):
                self.assertFalse((self.home / directory).is_symlink())
                for name in files:
                    self.assert_linked(f"{directory}/{name}", repo=repo)

        self.assertFalse((self.home / ".config/zsh/test_zshrc_functions.py").exists())

        for target, source in MACOS_ONLY_LINKS.items():
            with self.subTest(target=target):
                if IS_MACOS:
                    self.assert_linked(target, source, repo=repo)
                else:
                    self.assertFalse((self.home / target).exists())


class RootInstallTest(InstallTestCase):
    def test_installs_when_invoked_outside_repository(self) -> None:
        run_install(REPO, self.home, cwd=self.temp)
        self.assert_installed()

    def test_rerun_keeps_existing_links_without_creating_backups(self) -> None:
        for _ in range(2):
            run_install(REPO, self.home, cwd=REPO)

        self.assert_installed()
        backups = [p for p in self.home.rglob("*.bk")]
        self.assertEqual(backups, [])

    def test_rejects_unknown_option(self) -> None:
        result = subprocess.run(
            ["bash", str(REPO / "install.sh"), "--bogus"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("unknown option", result.stderr)

    def test_backs_up_existing_config(self) -> None:
        nvim_config = self.home / ".config/nvim"
        nvim_config.mkdir(parents=True)
        (nvim_config / "init.lua").write_text("-- existing config\n")
        zshrc = self.home / ".config/zsh/.zshrc"
        zshrc.parent.mkdir(parents=True)
        zshrc.write_text("# existing zshrc\n")

        run_install(REPO, self.home)

        self.assert_linked(".config/nvim")
        self.assertEqual(
            (self.home / ".config/nvim.bk/init.lua").read_text(),
            "-- existing config\n",
        )
        self.assert_linked(".config/zsh/.zshrc")
        self.assertEqual(
            (self.home / ".config/zsh/.zshrc.bk").read_text(), "# existing zshrc\n"
        )

    def test_existing_backup_warns_and_continues(self) -> None:
        (self.home / ".zprofile").write_text("# existing\n")
        (self.home / ".zprofile.bk").write_text("# older backup\n")

        result = run_install(REPO, self.home)

        self.assertIn(".zprofile.bk", result.stderr)
        self.assertIn("warning(s)", result.stdout)
        self.assertEqual((self.home / ".zprofile").read_text(), "# existing\n")
        # Everything after the failed link was still installed.
        self.assert_linked(".gitconfig")
        self.assert_linked(".local/bin/clip")

    @unittest.skipUnless(shutil.which("zsh"), "zsh not installed")
    def test_login_shell_reads_zprofile(self) -> None:
        run_install(REPO, self.home)
        env = {k: v for k, v in os.environ.items() if k != "ZDOTDIR"}
        env["HOME"] = str(self.home)

        result = subprocess.run(
            ["zsh", "-l", "-c", "print -r -- $NNN_FIFO"],
            check=True,
            env=env,
            capture_output=True,
            text=True,
        )

        self.assertEqual(result.stdout.strip(), "/tmp/nnn.fifo")


class DirectoryLinkMigrationTest(InstallTestCase):
    """Installs from a copy of the repo, so the test can add files to it."""

    def setUp(self) -> None:
        super().setUp()
        self.repo = self.temp / "repo"
        # Copy git's metadata and the files it knows about, but none of the
        # ignored runtime state.
        shutil.copytree(REPO / ".git", self.repo / ".git", symlinks=True)
        files = subprocess.run(
            ["git", "-C", str(REPO), "ls-files", "-z", "--cached", "--others",
             "--exclude-standard"],
            check=True,
            capture_output=True,
            text=True,
        ).stdout.split("\0")
        for name in filter(None, files):
            source = REPO / name
            if not os.path.lexists(source):
                continue
            (self.repo / name).parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(source, self.repo / name, follow_symlinks=False)

    def test_converts_directory_links_and_moves_ignored_files_out(self) -> None:
        repo_home = self.repo / "home"
        # Runtime files that piled up in the repo through the old directory links.
        (repo_home / ".local/bin/claude").write_text("binary\n")
        (repo_home / ".config/zsh/.zshrc-work-functions").write_text("# work\n")
        (repo_home / ".config/opencode/node_modules/pkg").mkdir(parents=True)
        (repo_home / ".config/opencode/node_modules/pkg/index.js").write_text("")
        # A new script that isn't committed yet, but isn't ignored either.
        (repo_home / ".local/bin/new-script").write_text("#!/bin/sh\n")

        for directory in PER_FILE_DIRS:
            target = self.home / directory
            target.parent.mkdir(parents=True, exist_ok=True)
            target.symlink_to(repo_home / directory)

        result = run_install(self.repo, self.home)

        for directory in PER_FILE_DIRS:
            self.assertFalse((self.home / directory).is_symlink())
        self.assert_linked(".local/bin/gcm", repo=self.repo)
        self.assert_linked(".local/bin/new-script", repo=self.repo)

        moved = {
            ".local/bin/claude": "binary\n",
            ".config/zsh/.zshrc-work-functions": "# work\n",
            ".config/opencode/node_modules/pkg/index.js": "",
        }
        for path, content in moved.items():
            with self.subTest(path=path):
                self.assertFalse((self.home / path).is_symlink())
                self.assertEqual((self.home / path).read_text(), content)
                self.assertFalse((repo_home / path).exists())
        self.assertNotIn("warning", result.stderr)

    def test_removes_links_to_deleted_files(self) -> None:
        run_install(self.repo, self.home)
        subprocess.run(
            ["git", "-C", str(self.repo), "rm", "-q", "home/.local/bin/git-dl"],
            check=True,
        )

        run_install(self.repo, self.home)

        self.assertFalse(os.path.lexists(self.home / ".local/bin/git-dl"))
        self.assert_linked(".local/bin/gcm", repo=self.repo)


if __name__ == "__main__":
    unittest.main()
