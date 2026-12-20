#!/usr/bin/env python3
"""Upload a verified complete DMG once; GitHub assembles and verifies draft DMG/ZIP assets."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile


def gh(*args, **kwargs):
    return subprocess.check_output(["gh", *args], text=True, **kwargs)


def sha(path):
    h = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("dmg", type=Path)
    p.add_argument("--repo", default="mxhm11cr/WinShell")
    p.add_argument("--tag", default="v0.1.0")
    args = p.parse_args()
    dmg = args.dmg.resolve()
    releases = json.loads(gh("api", "repos/" + args.repo + "/releases?per_page=100"))
    release = next((item for item in releases if item["tag_name"] == args.tag), None)
    if not release or not release["draft"]:
        raise SystemExit("Refusing to modify a published release")
    subprocess.run(["hdiutil", "verify", str(dmg)], check=True, stdout=subprocess.DEVNULL)
    checksum = sha(dmg)
    prefix = "winshell-upload-" + checksum[:12]
    with tempfile.TemporaryDirectory(prefix="WinShell-draft-upload.") as directory:
        directory = Path(directory)
        parts = []
        with dmg.open("rb") as stream:
            while True:
                data = stream.read(32 * 1024 * 1024)
                if not data:
                    break
                path = directory / (prefix + "-part-{:03d}".format(len(parts)))
                path.write_bytes(data)
                parts.append({"name": path.name, "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        manifest = {"schema": 1, "name": dmg.name, "bytes": dmg.stat().st_size, "sha256": checksum, "parts": parts}
        path = directory / (prefix + "-manifest.json")
        path.write_text(json.dumps(manifest, indent=2) + "\n")
        existing = {asset["name"]: asset for asset in release["assets"]}

        def upload(item):
            previous = existing.get(item["name"])
            if previous and previous.get("digest") == "sha256:" + item["sha256"]:
                print("Reusing", item["name"], flush=True)
                return
            environment = dict(os.environ, GODEBUG="http2client=0")
            subprocess.run(["gh", "release", "upload", args.tag, str(directory / item["name"]),
                            "--clobber", "--repo", args.repo], env=environment, check=True)
            print("Uploaded", item["name"], flush=True)

        # Each independent part has its own connection and can be reused after an interrupted upload.
        with ThreadPoolExecutor(max_workers=8) as pool:
            list(pool.map(upload, parts))
        subprocess.run(["gh", "release", "upload", args.tag, str(path), "--clobber", "--repo", args.repo], check=True)
        subprocess.run(["gh", "workflow", "run", "assemble-draft.yml", "--repo", args.repo, "--ref", "main",
                        "-f", "tag=" + args.tag, "-f", "manifest=" + path.name], check=True)
        print("Dispatched draft assembly; no release was published.", flush=True)


if __name__ == "__main__":
    main()
