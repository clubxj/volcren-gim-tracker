#!/usr/bin/env python3
"""Regenerates plugin/data/ from the newest upstream sources and records them in upstream.json.

The original plugin's behaviour is ported by hand, so upstream.json also keeps the commit it was ported from
(tracker.ported). Changes to its Java since then are written to the file given with --changes, if any.
"""

import argparse
import json
import re
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / "plugin" / "data"
RECORD = ROOT / "upstream.json"

RUNELITE = "runelite/runelite"
TRACKER = "christoabrown/group-ironmen-tracker"
SITE = "christoabrown/group-ironmen"
API = "runelite-api/src/main/java/net/runelite/api"
ITEM_MANAGER = "runelite-client/src/main/java/net/runelite/client/game/ItemManager.java"
TRACKER_JAVA = "src/main/java/men/groupiron"
SITE_QUESTS = "site/public/data/quest_data.json"
MAX_DIFF_LETTERS = 50_000


class Unexpected(Exception):
    """An upstream file no longer looks the way this script reads it."""


def git(*args, cwd=None):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout


def fetch(repo, commit, path):
    url = f"https://raw.githubusercontent.com/{repo}/{commit}/{path}"
    with urllib.request.urlopen(url, timeout=60) as response:
        return response.read().decode("utf-8")


def head(repo):
    return git("ls-remote", f"https://github.com/{repo}", "HEAD").split()[0]


def newest_release(listing):
    """The newest runelite-parent-x.y.z in the output of git ls-remote --tags, and its commit."""
    found = {}
    for commit, name in re.findall(r"^(\w+)\trefs/tags/runelite-parent-([\d.]+?)(?:\^\{\})?$", listing, re.M):
        found[tuple(int(part) for part in name.split("."))] = commit
    if not found:
        raise Unexpected("RuneLite has no release tags")
    version = max(found)
    return ".".join(map(str, version)), found[version]


def without_comments(java):
    return re.sub(r"/\*.*?\*/|//[^\n]*", "", java, flags=re.S)


def quest_ids(java):
    ids = [int(number) for number in re.findall(r'^\s*[A-Z][A-Z0-9_]*\((\d+), "', without_comments(java), re.M)]
    if len(ids) < 200 or len(set(ids)) != len(ids):
        raise Unexpected(f"Quest.java gave {len(ids)} quests, {len(set(ids))} of them different")
    return sorted(ids)


def site_quests(text):
    shown = {int(number): quest["name"] for number, quest in json.loads(text).items() if not quest.get("hidden")}
    if len(shown) < 200:
        raise Unexpected(f"the site lists only {len(shown)} quests")
    if not all(name.isascii() and name.isprintable() for name in shown.values()):
        raise Unexpected("the site lists a quest name with odd characters")
    return dict(sorted(shown.items()))


def int_array(java, name):
    body = re.search(rf"int\[\]\s+{name}\s*=\s*new int\[\]\s*\{{(.*?)\}}", without_comments(java), re.S)
    if body is None:
        raise Unexpected(f"AchievementDiaryState.java has no {name}")
    return [int(number) for number in re.findall(r"\d+", body.group(1))]


def diaries(java):
    varps, varbits = int_array(java, "diaryVarps"), int_array(java, "diaryVarbits")
    if len(varps) < 20 or len(varbits) < 30:
        raise Unexpected(f"the diaries gave {len(varps)} varps and {len(varbits)} varbits")
    if java.index("getVarpValue") > java.index("getVarbitValue"):
        raise Unexpected("the diaries no longer send varps before varbits")
    return varps, varbits


def skills(java):
    body = re.search(r"return new int\[\]\s*\{(.*?)\};", java, re.S)
    names = re.findall(r'skillXpMap\.get\("(\w+)"\)', body.group(1)) if body else []
    if len(names) < 24:
        raise Unexpected(f"SkillState.java gave {len(names)} skills")
    return names


def worn_items(java, ids_java):
    pairs = re.findall(r"put\(ItemID\.(\w+),\s*ItemID\.(\w+)\)", without_comments(java))
    numbers = {}
    for name, number in re.findall(r"int (\w+) = (\d+);", ids_java):
        # Nested classes repeat the names for the noted and placeholder copies; the item itself comes first
        numbers.setdefault(name, number)
    missing = [name for pair in pairs for name in pair if name not in numbers]
    if len(pairs) < 50 or missing:
        raise Unexpected(f"ItemManager.java gave {len(pairs)} worn items, without an id: {missing[:5]}")
    return dict(sorted((int(numbers[worn]), int(numbers[held])) for worn, held in pairs))


def excluded_worlds(types_java, manager_java):
    masks = {}
    for name, value, shift in re.findall(r"^\s*([A-Z_]+)\((\d+)(?: << (\d+))?\)", types_java, re.M):
        masks[name] = int(value) << int(shift or 0)
    body = re.search(r"boolean isBadWorldType\(\).*?return true;", manager_java, re.S)
    names = re.findall(r"WorldType\.([A-Z_]+)", body.group(0)) if body else []
    if len(names) < 4 or any(name not in masks for name in names):
        raise Unexpected(f"DataManager.java excludes the world types {names}")
    total = 0
    for name in names:
        total |= masks[name]
    return total


def luau_list(name, values):
    lines = "\n".join(f"\t{value}," for value in values)
    return f"local {name}: {{ number }} = {{\n{lines}\n}}\n"


def quoted(text):
    return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'


def write(name, body):
    DATA.mkdir(parents=True, exist_ok=True)
    (DATA / name).write_text(f"--!strict\n{body}", encoding="utf-8")


def write_quests(quests):
    names = "\n".join(f"\t{quoted(name)}," for name in quests.values())
    write("quests.luau", f"local names: {{ string }} = {{\n{names}\n}}\n\nreturn names\n")


def write_diaries(varps, varbits):
    lists = luau_list("varps", varps) + "\n" + luau_list("varbits", varbits)
    write("diaries.luau", f"{lists}\nreturn {{ varps = varps, varbits = varbits }}\n")


def write_skills(names):
    lines = "\n".join(f"\t{quoted(name)}," for name in names)
    write("skills.luau", f"local names: {{ string }} = {{\n{lines}\n}}\n\nreturn names\n")


def write_worn_items(items):
    lines = "\n".join(f"\t[{worn}] = {held}," for worn, held in items.items())
    write("worn_items.luau", f"local held_id: {{ [number]: number }} = {{\n{lines}\n}}\n\nreturn held_id\n")


def write_worlds(mask):
    write("worlds.luau", f"return {{ EXCLUDED_TYPES = {mask} }}\n")


def tracker_changes(ported, newest):
    """What changed in the original plugin's Java since the commit it was ported from, as Markdown."""
    if ported == newest:
        return None
    with tempfile.TemporaryDirectory() as folder:
        git("clone", "-q", f"https://github.com/{TRACKER}", folder)
        diff = git("diff", ported, newest, "--", "src/main", cwd=folder)
        subjects = git("log", "--format=%h %s", f"{ported}..{newest}", cwd=folder)
    if not diff:
        return None
    if len(diff) > MAX_DIFF_LETTERS:
        diff = diff[:MAX_DIFF_LETTERS] + "\n[cut off, see the comparison]\n"
    return (
        f"The original plugin changed since it was ported: "
        f"https://github.com/{TRACKER}/compare/{ported}...{newest}\n\n````\n{subjects}\n````\n\n"
        "The installed plugin keeps working without this. New ids for diaries and skills are already taken over; "
        "anything else has to be ported by hand. Then set `tracker.ported` in `upstream.json` to "
        f"`{newest}`, which closes this issue.\n\n````diff\n{diff}````\n"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--changes", type=Path, help="where to describe unported changes to the original plugin")
    options = parser.parse_args()

    record = json.loads(RECORD.read_text())
    version, runelite = newest_release(git("ls-remote", "--tags", f"https://github.com/{RUNELITE}"))
    tracker, site = head(TRACKER), head(SITE)

    listed = quest_ids(fetch(RUNELITE, runelite, f"{API}/Quest.java"))
    shown = site_quests(fetch(SITE, site, SITE_QUESTS))
    if listed == list(shown):
        write_quests(shown)
    else:
        odd = sorted(set(listed) ^ set(shown))
        print(f"::warning::RuneLite {version} and the site disagree on the quests {odd}, so the old list stays.")

    write_diaries(*diaries(fetch(TRACKER, tracker, f"{TRACKER_JAVA}/AchievementDiaryState.java")))
    write_skills(skills(fetch(TRACKER, tracker, f"{TRACKER_JAVA}/SkillState.java")))
    manager = fetch(TRACKER, tracker, f"{TRACKER_JAVA}/DataManager.java")
    write_worlds(excluded_worlds(fetch(RUNELITE, runelite, f"{API}/WorldType.java"), manager))
    ids = fetch(RUNELITE, runelite, f"{API}/gameval/ItemID.java")
    write_worn_items(worn_items(fetch(RUNELITE, runelite, ITEM_MANAGER), ids))

    record["runelite"] = {"version": version, "commit": runelite}
    record["site"] = {"commit": site}
    record["tracker"]["commit"] = tracker
    RECORD.write_text(json.dumps(record, indent="\t") + "\n")

    changes = tracker_changes(record["tracker"]["ported"], tracker)
    if options.changes:
        options.changes.write_text(changes or "")
    print(f"RuneLite {version}, tracker {tracker[:7]}, site {site[:7]}, unported changes: {'yes' if changes else 'no'}")


if __name__ == "__main__":
    try:
        main()
    except Unexpected as problem:
        sys.exit(f"::error::{problem}")
