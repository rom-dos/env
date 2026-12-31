import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


IS_MACOS = sys.platform == "darwin"


class RootInstallTest(unittest.TestCase):
    def setUp(self) -> None:
        self.install_script = Path(__file__).with_name("install.sh").resolve()
        self.nvim_source_dir = self.install_script.parent / "home/.config/nvim"
        self.ghostty_source_dir = self.install_script.parent / "home/.config/ghostty"
        self.starship_source_file = (
            self.install_script.parent / "home/.config/starship.toml"
        )
        self.rex_source_dir = self.install_script.parent / "home/.config/rex"
        self.zsh_source_dir = self.install_script.parent / "home/.config/zsh"
        self.zprofile_source_file = self.install_script.parent / "home/.zprofile"
        self.repo_home = self.install_script.parent / "home"

    def test_installs_when_invoked_outside_repository(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            temp_path = Path(temp_dir)
            home = temp_path / "home"
            home.mkdir()
            env = os.environ.copy()
            env["HOME"] = str(home)

            subprocess.run(
                ["bash", str(self.install_script), "--links-only"],
                check=True,
                cwd=temp_path,
                env=env,
                capture_output=True,
                text=True,
            )

            self.assertEqual(
                (home / ".config/nvim").resolve(), self.nvim_source_dir
            )
            self.assertEqual(
                (home / ".config/starship.toml").resolve(),
                self.starship_source_file,
            )
            self.assertEqual((home / ".config/zsh").resolve(), self.zsh_source_dir)
            self.assertEqual(
                (home / ".zprofile").resolve(), self.zprofile_source_file
            )
            for target in (
                ".zshenv",
                ".config/opencode",
                ".gitignore_global",
            ):
                with self.subTest(target=target):
                    self.assertEqual(
                        (home / target).resolve(), self.repo_home / target
                    )
            self.assert_macos_only_links(home)

    def test_rejects_unknown_option(self) -> None:
        result = subprocess.run(
            ["bash", str(self.install_script), "--bogus"],
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 2)
        self.assertIn("unknown option", result.stderr)

    def assert_macos_only_links(self, home: Path) -> None:
        macos_only = {
            ".config/ghostty": self.ghostty_source_dir,
            ".config/rex": self.rex_source_dir,
            ".aerospace.toml": self.repo_home / ".aerospace.toml",
            ".gitconfig.os": self.repo_home / ".gitconfig.darwin",
        }
        for target, source in macos_only.items():
            with self.subTest(target=target):
                if IS_MACOS:
                    self.assertTrue((home / target).is_symlink())
                    self.assertEqual((home / target).resolve(), source)
                else:
                    self.assertFalse((home / target).exists())

    def test_backs_up_existing_config(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            home = Path(temp_dir)
            nvim_config = home / ".config/nvim"
            nvim_config.mkdir(parents=True)
            (nvim_config / "init.lua").write_text("-- existing config\n")
            env = os.environ.copy()
            env["HOME"] = str(home)

            subprocess.run(
                ["bash", str(self.install_script), "--links-only"],
                check=True,
                env=env,
                capture_output=True,
                text=True,
            )

            self.assertTrue(nvim_config.is_symlink())
            self.assertEqual(nvim_config.resolve(), self.nvim_source_dir)
            self.assertEqual(
                (home / ".config/nvim.bk/init.lua").read_text(),
                "-- existing config\n",
            )

    def test_rerun_keeps_existing_link_without_creating_backup(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            home = Path(temp_dir) / "home"
            home.mkdir()
            env = os.environ.copy()
            env["HOME"] = str(home)

            for _ in range(2):
                subprocess.run(
                    ["bash", str(self.install_script), "--links-only"],
                    check=True,
                    cwd=self.install_script.parent,
                    env=env,
                    capture_output=True,
                    text=True,
                )

            self.assertEqual(
                (home / ".config/nvim").resolve(), self.nvim_source_dir
            )
            self.assertEqual(
                (home / ".config/starship.toml").resolve(),
                self.starship_source_file,
            )
            self.assertEqual((home / ".config/zsh").resolve(), self.zsh_source_dir)
            self.assertEqual(
                (home / ".zprofile").resolve(), self.zprofile_source_file
            )
            self.assert_macos_only_links(home)
            self.assertFalse((home / ".config/rex.bk").exists())
            self.assertFalse((home / ".config/nvim.bk").exists())
            self.assertFalse((home / ".config/ghostty.bk").exists())
            self.assertFalse((home / ".config/starship.toml.bk").exists())
            self.assertFalse((home / ".config/zsh.bk").exists())
            self.assertFalse((home / ".zprofile.bk").exists())


if __name__ == "__main__":
    unittest.main()
