import importlib.util
import json
import os
from pathlib import Path
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]


class DraftReleaseTests(unittest.TestCase):
    def setUp(self):
        spec = importlib.util.spec_from_file_location("assemble_draft", ROOT / "scripts/assemble-draft.py")
        self.module = importlib.util.module_from_spec(spec)
        with patch.dict(os.environ, GITHUB_REPOSITORY="owner/repo", RELEASE_TAG="v0.1.0", UPLOAD_MANIFEST="test"):
            spec.loader.exec_module(self.module)

    def test_finds_draft_without_an_existing_git_tag(self):
        release = {"tag_name": "v0.1.0", "draft": True, "assets": []}
        with patch.object(self.module, "gh", return_value=json.dumps([release])) as call:
            self.assertEqual(self.module.draft(), release)
        self.assertIn("releases?per_page=100", call.call_args.args[1])

    def test_refuses_published_release(self):
        with patch.object(self.module, "gh", return_value=json.dumps([{"tag_name": "v0.1.0", "draft": False}])):
            with self.assertRaisesRegex(RuntimeError, "published"):
                self.module.draft()

    def test_refuses_missing_release(self):
        with patch.object(self.module, "gh", return_value="[]"):
            with self.assertRaises(RuntimeError):
                self.module.draft()


if __name__ == "__main__":
    unittest.main()
