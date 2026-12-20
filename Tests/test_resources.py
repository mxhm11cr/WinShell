import importlib.util
import json
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location("resources", Path(__file__).resolve().parents[1] / "Scripts/resources.py")
resources = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(resources)


class ResourceSnapshotTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.source = self.root / "personal state"
        self.out = self.root / "Application.app/Contents/Resources"
        self.source.mkdir()
        (self.source / "WindowsAssets").mkdir()
        (self.source / "WindowsAssets/manifest.txt").write_text("edition: Test\n")
        self.root_patch = patch.object(resources, "ROOT", self.root)
        self.root_patch.start()

    def tearDown(self):
        self.root_patch.stop()
        self.temp.cleanup()

    def stage(self, prefs=None, profile="local"):
        result = type("Result", (), {"returncode": 0, "stdout": plistlib.dumps(prefs or {})})()
        with patch.object(resources.subprocess, "run", return_value=result):
            resources.stage(self.source, self.out, profile)

    def test_snapshot_is_byte_identical_and_detects_tampering(self):
        icon = self.source / "WindowsAssets/original.ico"
        icon.write_bytes(bytes(range(256)))
        (self.source / "WindowsAssets/.DS_Store").write_bytes(b"Finder metadata")
        self.stage()
        expected = resources.inventory(self.source)
        self.assertEqual(expected, resources.inventory(self.out))
        self.assertFalse((self.out / "WindowsAssets/.DS_Store").exists())
        (self.out / "WindowsAssets/original.ico").write_bytes(b"wrong copy")
        with self.assertRaisesRegex(ValueError, "inventory mismatch"):
            resources.verify(self.out)

    def test_wallpaper_is_portable_and_personal_paths_are_not_exported(self):
        wallpaper = self.source / "WindowsAssets/raw/Windows/Web/img19.jpg"
        wallpaper.parent.mkdir(parents=True)
        wallpaper.write_bytes(b"original wallpaper")
        self.stage({"wallpaper": str(wallpaper), "accentColor": "0088FF", "explorerRecent": ["/Users/someone/private"]})
        prefs = plistlib.loads((self.out / "ResourceDefaults.plist").read_bytes())
        self.assertEqual(prefs["wallpaper"], "winshell-resource:WindowsAssets/raw/Windows/Web/img19.jpg")
        self.assertEqual(prefs["accentColor"], "0088FF")
        self.assertNotIn("explorerRecent", prefs)

    def test_custom_wallpaper_is_copied_without_its_original_path(self):
        wallpaper = self.root / "my picture.jpg"
        wallpaper.write_bytes(b"custom wallpaper")
        self.stage({"wallpaper": str(wallpaper)})
        prefs = plistlib.loads((self.out / "ResourceDefaults.plist").read_bytes())
        self.assertEqual(prefs["wallpaper"], "winshell-resource:Assets/Wallpapers/wallpaper.jpg")
        self.assertEqual((self.out / "Assets/Wallpapers/wallpaper.jpg").read_bytes(), wallpaper.read_bytes())

    def test_missing_local_snapshot_fails(self):
        (self.source / "WindowsAssets/manifest.txt").unlink()
        with self.assertRaisesRegex(ValueError, "not found"):
            self.stage()

    def test_external_symlinks_fail(self):
        (self.source / "WindowsAssets/outside").symlink_to(self.root / "private.txt")
        with self.assertRaisesRegex(ValueError, "symlinks"):
            self.stage()

    def test_redistributable_profile_never_reads_private_assets_or_preferences(self):
        with patch.object(resources, "audit", side_effect=AssertionError("private import read")), \
             patch.object(resources.subprocess, "run", side_effect=AssertionError("private preferences read")):
            resources.stage(self.source, self.out, "redistributable")
        self.assertFalse((self.out / "WindowsAssets").exists())
        self.assertEqual(plistlib.loads((self.out / "ResourceDefaults.plist").read_bytes()), {})

    def test_redistributable_pack_requires_complete_license_records(self):
        pack = self.root / "Resources/Redistributable/Assets/icons"
        pack.mkdir(parents=True)
        (pack / "unreviewed.png").write_bytes(b"unreviewed asset")
        with self.assertRaisesRegex(ValueError, "file list differ"):
            self.stage(profile="redistributable")


if __name__ == "__main__":
    unittest.main()
