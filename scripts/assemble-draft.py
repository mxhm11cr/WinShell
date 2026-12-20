#!/usr/bin/env python3
"""Reconstruct a complete DMG from checked upload parts, verify it, and update only a draft."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent.parent
REPO = os.environ["GITHUB_REPOSITORY"]
TAG = os.environ["RELEASE_TAG"]
MANIFEST = os.environ["UPLOAD_MANIFEST"]


def gh(*args):
    return subprocess.check_output(["gh", *args], text=True)


def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def draft():
    releases = json.loads(gh("api", "repos/" + REPO + "/releases?per_page=100"))
    release = next((item for item in releases if item["tag_name"] == TAG), None)
    if not release or not release["draft"]:
        raise RuntimeError("Refusing to modify a published release")
    return release


def main():
    if not re.fullmatch(r"winshell-upload-[a-f0-9]{12}-manifest\.json", MANIFEST):
        raise ValueError("Invalid upload manifest asset name")
    draft()
    with tempfile.TemporaryDirectory(prefix="WinShell-draft-assembly.") as directory:
        directory = Path(directory)
        gh("release", "download", TAG, "--repo", REPO, "--pattern", MANIFEST, "--dir", str(directory))
        manifest = json.loads((directory / MANIFEST).read_text())
        name = manifest["name"]
        if manifest.get("schema") != 1 or not re.fullmatch(r"WinShell-[0-9.]+-Local\.dmg", name):
            raise ValueError("Invalid complete build manifest")
        prefix = MANIFEST.removesuffix("-manifest.json")
        dmg = directory / name
        with dmg.open("wb") as output:
            for index, part in enumerate(manifest["parts"]):
                expected_name = prefix + "-part-{:03d}".format(index)
                if part["name"] != expected_name:
                    raise ValueError("Invalid upload part sequence")
                gh("release", "download", TAG, "--repo", REPO, "--pattern", expected_name, "--dir", str(directory))
                path = directory / expected_name
                if path.stat().st_size != part["bytes"] or sha(path) != part["sha256"]:
                    raise ValueError("Upload part verification failed: " + expected_name)
                output.write(path.read_bytes())
        if dmg.stat().st_size != manifest["bytes"] or sha(dmg) != manifest["sha256"]:
            raise ValueError("Reconstructed DMG differs from the tested complete local build")
        subprocess.run(["hdiutil", "verify", str(dmg)], check=True)
        mount = directory / "mounted"; mount.mkdir()
        subprocess.run(["hdiutil", "attach", "-readonly", "-nobrowse", "-noautoopen", "-mountpoint", str(mount), str(dmg)], check=True)
        app = directory / "WinShell.app"
        try:
            if (mount / "Credits.txt").read_bytes() != (ROOT / "docs/credits.md").read_bytes():
                raise ValueError("DMG credits differ from the release source")
            subprocess.run(["ditto", "--norsrc", "--noextattr", "--noqtn", str(mount / "WinShell.app"), str(app)], check=True)
        finally:
            subprocess.run(["hdiutil", "detach", str(mount), "-quiet"], check=True)
        subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
        subprocess.run(["python3", "-I", str(ROOT / "scripts/resources.py"), "verify", "--destination", str(app / "Contents/Resources")], check=True)
        zipfile = dmg.with_suffix(".zip")
        subprocess.run(["ditto", "-c", "-k", "--keepParent", str(app), str(zipfile)], check=True)
        checksums = dmg.with_suffix(".sha256")
        expected = {path.name: sha(path) for path in [dmg, zipfile]}
        checksums.write_text("".join(value + "  " + key + "\n" for key, value in expected.items()))
        expected[checksums.name] = sha(checksums)
        draft()
        gh("release", "upload", TAG, str(dmg), str(zipfile), str(checksums), "--clobber", "--repo", REPO)
        remote = {asset["name"]: asset for asset in draft()["assets"]}
        for filename, checksum in expected.items():
            if remote[filename].get("digest") != "sha256:" + checksum:
                raise ValueError("GitHub asset digest mismatch: " + filename)
        gh("release", "edit", TAG, "--repo", REPO, "--draft", "--target", os.environ["GITHUB_SHA"],
           "--title", "WinShell " + TAG.removeprefix("v"), "--notes-file", str(ROOT / "docs/release-notes.md"))
        # Only remove superseded assets after all complete artifacts pass server-side digest checks.
        obsolete = [part["name"] for part in manifest["parts"]] + [MANIFEST]
        version = TAG.removeprefix("v")
        obsolete += ["WinShell-" + version + ext for ext in [".dmg", ".zip", ".sha256"]]
        draft()
        for filename in obsolete:
            if filename in remote:
                gh("release", "delete-asset", TAG, filename, "--repo", REPO, "--yes")
        print("Complete draft assets verified and updated. The release remains unpublished.")


if __name__ == "__main__":
    main()
