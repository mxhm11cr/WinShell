#!/usr/bin/env python3
"""Stage and audit resource snapshots; no downloads or third-party Python packages."""
import argparse
import collections
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent.parent
DIRECTORIES = ("WindowsAssets", "Assets")
PREFS = {
    "accentColor", "windowsIcons", "taskbarAlignment", "taskbarSearch", "taskbarTaskView",
    "startRecent", "hideDock", "hideMenuBar", "hideDesktopIcons", "matchWallpaper",
    "replaceFinder", "replaceSettings", "logonSound", "explorerSort", "explorerSortAsc", "explorerView",
}


def digest(path):
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def files(base):
    if base.is_symlink():
        raise ValueError("Resource symlinks are not portable: " + str(base))
    if not base.is_dir():
        return []
    result = []
    for path in sorted(base.rglob("*")):
        if path.name == ".DS_Store":
            continue
        if path.is_symlink():
            raise ValueError("Resource symlinks are not portable: " + str(path))
        if path.is_file():
            result.append(path)
    return result


def inventory(base):
    return {p.relative_to(base).as_posix(): {"bytes": p.stat().st_size, "sha256": digest(p)}
            for directory in DIRECTORIES for p in files(base / directory)}


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")


def references():
    refs = set()
    for path in (ROOT / "src/winshell").rglob("*.swift"):
        text = path.read_text()
        # All literal icon references, including dictionary values and Explorer known folders.
        refs.update(re.findall(r'"((?:imageres|explorer|msedge|SystemSettings|Taskmgr|notepad|web|zipfldr|eventvwr|msinfo32|settings)/[A-Za-z0-9_-]+)"', text))
    return sorted(refs)


def audit(source):
    items = inventory(source)
    windows = source / "WindowsAssets"
    refs = references()
    missing = [r for r in refs if not any((windows / "icons" / (r + e)).is_file() for e in (".ico", ".png"))]
    categories = collections.Counter()
    for name in items:
        categories[Path(name).suffix.lower() or "(no extension)"] += 1
    return {
        "source": str(source), "files": len(items), "bytes": sum(v["bytes"] for v in items.values()),
        "extensions": dict(categories), "iconReferences": refs, "missingIconReferences": missing,
        "redistribution": "Windows import and overrides: authorization not established; local snapshot only.",
        "inventory": items,
    }


def stage(source, destination, profile):
    destination.mkdir(parents=True, exist_ok=True)
    for directory in DIRECTORIES:
        target = destination / directory
        if target.exists():
            shutil.rmtree(target)
    report = audit(source) if profile == "local" else {"files": 0, "bytes": 0, "inventory": {}}
    if profile == "local":
        if not (source / "WindowsAssets/manifest.txt").is_file():
            raise ValueError("Complete local Windows resource import not found at " + str(source)
                             + ". Import once, set WINSHELL_RESOURCE_SOURCE, or use --profile redistributable.")
        if report["missingIconReferences"]:
            raise ValueError("Local resource snapshot has missing icons: " + ", ".join(report["missingIconReferences"]))
        for directory in DIRECTORIES:
            if (source / directory).is_dir():
                shutil.copytree(source / directory, destination / directory, ignore=shutil.ignore_patterns(".DS_Store"))
        defaults = subprocess.run(["/usr/bin/defaults", "export", "com.winshell.shell", "-"], capture_output=True)
        values = plistlib.loads(defaults.stdout) if defaults.returncode == 0 else {}
        config = {k: v for k, v in values.items() if k in PREFS}
        wallpaper = values.get("wallpaper")
        if wallpaper:
            if wallpaper.startswith("winshell-resource:"):
                config["wallpaper"] = wallpaper
            else:
                resolved = Path(wallpaper)
                for directory in DIRECTORIES:
                    marker = "/" + directory + "/"
                    if marker in wallpaper:
                        relative = wallpaper.split(marker, 1)[1]
                        if (destination / directory / relative).is_file():
                            config["wallpaper"] = "winshell-resource:" + directory + "/" + relative
                            break
                else:
                    if resolved.is_file():
                        name = "wallpaper" + resolved.suffix.lower()
                        target = destination / "Assets/Wallpapers" / name
                        target.parent.mkdir(parents=True, exist_ok=True)
                        shutil.copy2(resolved, target)
                        config["wallpaper"] = "winshell-resource:Assets/Wallpapers/" + name
        # Pins are stored as application identifiers so they survive a different install path.
        pins = values.get("taskbarPinned")
        if pins is not None:
            config["bundledTaskbarPins"] = []
            for pin in pins:
                if pin.startswith("winshell:"):
                    config["bundledTaskbarPins"].append(pin)
                else:
                    info = Path(pin) / "Contents/Info.plist"
                    if info.is_file():
                        with info.open("rb") as f:
                            bundle_id = plistlib.load(f).get("CFBundleIdentifier")
                        if bundle_id:
                            config["bundledTaskbarPins"].append(bundle_id)
        (destination / "ResourceDefaults.plist").write_bytes(plistlib.dumps(config, sort_keys=True))
    else:
        # An optional curated pack requires a file-by-file license and hash record.
        # It never reads personal imports, preferences, or the developer's HOME.
        pack = ROOT / "resources/Redistributable"
        manifest_path = ROOT / "resources/Redistribution.json"
        approved = json.loads(manifest_path.read_text()).get("files", {}) if manifest_path.is_file() else {}
        actual = {p.relative_to(pack).as_posix(): p for p in files(pack)}
        if actual.keys() != approved.keys():
            raise ValueError("Redistributable resource pack and Redistribution.json file list differ")
        for name, path in actual.items():
            entry = approved[name]
            if not entry.get("license") or not entry.get("source") or digest(path) != entry.get("sha256"):
                raise ValueError("Missing license/source or incorrect hash: " + name)
            notice = entry.get("notice", "")
            if notice not in actual:
                raise ValueError("Missing bundled license notice for " + name)
            if name.startswith("/") or ".." in Path(name).parts or Path(name).parts[0] not in (*DIRECTORIES, "Licenses"):
                raise ValueError("Invalid resource pack path: " + name)
            target = destination / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, target)
        (destination / "ResourceDefaults.plist").write_bytes(plistlib.dumps({}))
    bundled = inventory(destination)
    # A full source hash inventory makes omissions, stale copies and unintended transformations fail the build.
    for name, expected in report["inventory"].items():
        if bundled.get(name) != expected:
            raise ValueError("Resource snapshot changed while copying: " + name)
    index = {"schema": 1, "profile": profile, "files": bundled, "iconReferences": references()}
    write_json(destination / "ResourceInventory.json", index)
    write_json(ROOT / "build" / profile / "resource-audit.json", report)
    print("Resources: {} files, {:.1f} MiB ({})".format(len(bundled), sum(v["bytes"] for v in bundled.values()) / 1024**2, profile))


def verify(destination):
    index = json.loads((destination / "ResourceInventory.json").read_text())
    current = inventory(destination)
    if current != index["files"]:
        changed = sorted(k for k in set(current) | set(index["files"]) if current.get(k) != index["files"].get(k))
        raise ValueError("Resource inventory mismatch: " + ", ".join(changed[:20]))
    for relative in ("scripts/winshell", "scripts/import-windows.sh", "scripts/peicons.py", "scripts/embedded_images.py",
                     "recovery/emergency-restore.sh", "watchdog/winshell-watchdog.sh", "AppIcon.icns", "ResourceDefaults.plist", "LICENSE", "NOTICE", "credits.md"):
        if not (destination / relative).is_file():
            raise ValueError("Missing application support file: " + relative)
    for relative in ("scripts/winshell", "scripts/import-windows.sh", "recovery/emergency-restore.sh", "watchdog/winshell-watchdog.sh"):
        if not os.access(destination / relative, os.X_OK):
            raise ValueError("Support script is not executable: " + relative)
    print("Verified {} resource files and all runtime/recovery support files".format(len(current)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("stage", "verify", "audit"))
    parser.add_argument("--profile", choices=("local", "redistributable"), default="local")
    parser.add_argument("--source", type=Path, default=Path(os.environ.get("WINSHELL_RESOURCE_SOURCE", os.environ.get("WINSHELL_STATE", str(Path.home() / "Library/Application Support/WinShell")))))
    parser.add_argument("--destination", type=Path)
    args = parser.parse_args()
    if args.action == "audit":
        print(json.dumps(audit(args.source), indent=2))
    elif args.action == "stage":
        stage(args.source, args.destination, args.profile)
    else:
        verify(args.destination)


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, KeyError, plistlib.InvalidFileException) as error:
        sys.exit("resources: " + str(error))
