#!/usr/bin/env python3
"""Packs plugin/ into dist/ under a new version if it changed since the last release.

Prints version=<version> when there is something to release, for GITHUB_OUTPUT, and nothing otherwise.
"""

import hashlib
import json
import re
import subprocess
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PLUGIN = ROOT / "plugin"
MANIFEST = PLUGIN / "manifest.json"
DIST = ROOT / "dist"
NAME = "group_ironmen_tracker"
MIDNIGHT = (2000, 1, 1, 0, 0, 0)


def git(*args, check=True):
    return subprocess.run(["git", *args], cwd=ROOT, check=check, capture_output=True, text=True)


def released():
    tags = [tag for tag in git("tag", "--list", "v*").stdout.split() if re.fullmatch(r"v\d+\.\d+\.\d+", tag)]
    return max(tags, key=lambda tag: [int(part) for part in tag[1:].split(".")], default=None)


def has_changed(tag):
    git("add", "--intent-to-add", "plugin")
    return git("diff", "--quiet", tag, "--", "plugin", ":!plugin/manifest.json", check=False).returncode != 0


def next_version(tag):
    text = MANIFEST.read_text()
    version = json.loads(text)["version"]
    if tag and [int(part) for part in version.split(".")] <= [int(part) for part in tag[1:].split(".")]:
        major, minor, patch = tag[1:].split(".")
        newer = f"{major}.{minor}.{int(patch) + 1}"
        MANIFEST.write_text(text.replace(f'"version": "{version}"', f'"version": "{newer}"'))
        version = newer
    return version


def pack():
    DIST.mkdir(exist_ok=True)
    archive = DIST / f"{NAME}.zip"
    files = [path for path in sorted(PLUGIN.rglob("*")) if path.is_file() and not path.name.startswith(".")]
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as packed:
        for path in files:
            entry = zipfile.ZipInfo(f"{NAME}/{path.relative_to(PLUGIN).as_posix()}", MIDNIGHT)
            entry.compress_type = zipfile.ZIP_DEFLATED
            packed.writestr(entry, path.read_bytes())
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    (DIST / f"{NAME}.zip.sha256").write_text(f"{digest}  {archive.name}\n")


def main():
    tag = released()
    manifest_version = json.loads(MANIFEST.read_text())["version"]
    if tag and not has_changed(tag) and f"v{manifest_version}" == tag:
        return
    version = next_version(tag)
    pack()
    print(f"version={version}")


if __name__ == "__main__":
    main()
