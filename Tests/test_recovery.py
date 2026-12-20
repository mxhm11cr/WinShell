"""Exercise the unmodified standalone recovery/watchdog with fake system commands."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


class RecoveryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.home = Path(self.temp.name)
        self.state = self.home / "state with spaces"
        self.backups = self.state / "backups"
        self.backups.mkdir(parents=True)
        self.bin = self.home / "mock-bin"
        self.bin.mkdir()
        self.trace = self.home / "commands.jsonl"
        mock = self.bin / "mock"
        mock.write_text('#!/usr/bin/python3\nimport json, os, sys\n'
                        'with open(os.environ["TEST_TRACE"], "a") as f: '
                        'f.write(json.dumps([os.path.basename(sys.argv[0])] + sys.argv[1:]) + "\\n")\n')
        mock.chmod(0o755)
        for name in ("defaults", "pkill", "killall", "launchctl", "osascript", "sleep"):
            (self.bin / name).symlink_to(mock)
        self.env = dict(os.environ, HOME=str(self.home), WINSHELL_STATE=str(self.state),
                        TEST_TRACE=str(self.trace), PATH=str(self.bin) + ":/usr/bin:/bin:/usr/sbin:/sbin")
        shutil.copy2(ROOT / "Recovery/emergency-restore.sh", self.state / "emergency-restore.sh")
        self.agent = self.home / "Library/LaunchAgents/com.winshell.session.plist"
        self.agent.parent.mkdir(parents=True)
        self.agent.write_text("test agent")
        (self.state / "enabled").touch()

    def tearDown(self):
        self.temp.cleanup()

    def commands(self):
        return [json.loads(line) for line in self.trace.read_text().splitlines()]

    def restore(self):
        subprocess.run(["/bin/bash", str(self.state / "emergency-restore.sh"), "packaging test"],
                       env=self.env, check=True, capture_output=True, timeout=15)

    def test_restore_preserves_types_restores_wallpaper_and_removes_agent_last(self):
        entries = {
            "com.apple.dock.autohide": "present\nboolean\n0\n",
            "com.apple.dock.autohide-delay": "present\nfloat\n0.5\n",
            "com.apple.finder.CreateDesktop": "absent\n",
            "NSGlobalDomain._HIHideMenuBar": "present\ninteger\n1\n",
        }
        for name, data in entries.items():
            (self.backups / name).write_text(data)
            (self.state / ("modified." + name)).touch()
        wallpaper = self.home / "Library/Application Support/com.apple.wallpaper/Store/Index.plist"
        wallpaper.parent.mkdir(parents=True)
        wallpaper.write_bytes(b"shell wallpaper")
        (self.backups / "wallpaper-Index.plist").write_bytes(b"original macOS wallpaper")
        self.restore()
        commands = self.commands()
        self.assertIn(["defaults", "write", "com.apple.dock", "autohide", "-bool", "false"], commands)
        self.assertIn(["defaults", "write", "com.apple.dock", "autohide-delay", "-float", "0.5"], commands)
        self.assertIn(["defaults", "delete", "com.apple.finder", "CreateDesktop"], commands)
        self.assertIn(["defaults", "write", "NSGlobalDomain", "_HIHideMenuBar", "-int", "1"], commands)
        self.assertEqual(wallpaper.read_bytes(), b"original macOS wallpaper")
        self.assertFalse(self.agent.exists())
        self.assertFalse((self.state / "enabled").exists())
        self.assertEqual(list(self.backups.iterdir()), [])
        self.assertEqual(commands[-1][0:2], ["launchctl", "bootout"])
        self.assertFalse(list(self.state.glob("modified.*")))
        # A second recovery must not delete or overwrite any unrelated preference.
        count = len(commands)
        self.restore()
        self.assertFalse(any(c[0] == "defaults" for c in self.commands()[count:]))

    def test_watchdog_restores_after_three_fast_failures(self):
        dummy = self.home / "fake shell"
        dummy.write_text('#!/bin/bash\nprintf "%s\\n" "$WINSHELL_LAUNCH" >> "$WINSHELL_STATE/test-launches"\nexit 1\n')
        dummy.chmod(0o755)
        env = dict(self.env, WINSHELL_APP_BIN=str(dummy))
        subprocess.run(["/bin/bash", str(ROOT / "Watchdog/winshell-watchdog.sh")],
                       env=env, capture_output=True, check=True, timeout=15)
        self.assertEqual((self.state / "test-launches").read_text().splitlines(), ["1", "2", "3"])
        self.assertIn("AUTO-RESTORE", (self.state / "watchdog.log").read_text())
        self.assertFalse((self.state / "enabled").exists())
        self.assertFalse(self.agent.exists())


if __name__ == "__main__":
    unittest.main()
