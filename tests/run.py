#!/usr/bin/env python3
"""Runs the plugin's tests in .build/: the real plugin and SDK modules, with the game replaced by tests/fake_globals.luau.

The fake lets through only the globals Volcren's own sandbox gives a plugin, read from its source in .client/.
With --server, it also plays a session against a real tracker server at that address (see tests/server.sh).
"""

import argparse
import json
import re
import shutil
import subprocess
import sys
import time
import unittest
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / ".build"
CLIENT = ROOT / ".client"
FAKE = '(require("@volcren/fake_globals") :: any).globals'
MEMBERS = ["Iron Tester", "Other Member"]


def allowed_globals():
    source = (CLIENT / "src/injector/src/sandbox.rs").read_text()
    listed = re.search(r"const PLUGIN_GLOBALS: &\[&str\] = &\[(.*?)\];", source, re.S)
    if listed is None:
        sys.exit("::error::Volcren's sandbox has no PLUGIN_GLOBALS any more")
    given = re.findall(r'globals\.set\("(plugin_\w+)"', source)
    given += re.findall(r'globals\.set\("(plugin_\w+)"', (CLIENT / "src/injector/src/plugins/runner.rs").read_text())
    return re.findall(r'"(\w+)"', listed.group(1)) + given


def build():
    shutil.rmtree(BUILD, ignore_errors=True)
    modules = BUILD / "modules"
    modules.mkdir(parents=True)
    for module in (CLIENT / "sdk/luau/modules").glob("*.luau"):
        (modules / module.name).write_text(re.sub(r"\b_G\b", FAKE, module.read_text()))
    names = "\n".join(f"\t{name} = true," for name in allowed_globals())
    (modules / "allowed_globals.luau").write_text(f"--!strict\nreturn {{\n{names}\n}} :: {{ [string]: boolean }}\n")
    shutil.copy(ROOT / "tests/fake_globals.luau", modules)
    shutil.copytree(ROOT / "plugin", BUILD / "plugin", ignore=shutil.ignore_patterns(".luaurc"))
    (BUILD / "tests").mkdir()
    for test in (ROOT / "tests").glob("*.luau"):
        shutil.copy(test, BUILD / "tests")
    (BUILD / ".luaurc").write_text('{ "aliases": { "volcren": "./modules" } }\n')


def luau(test, *arguments):
    command = ["luau", f"tests/{test}.luau", *(["-a", *arguments] if arguments else [])]
    return subprocess.run(command, cwd=BUILD, capture_output=True, text=True, timeout=120)


def ask(server, path, token=None, body=None):
    request = urllib.request.Request(server + path, data=body.encode() if body else None)
    request.add_header("Content-Type", "application/json; charset=utf-8")
    if token:
        request.add_header("Authorization", token)
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status, response.read().decode()
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode()


def check_against(server):
    """Sends what the plugin sends in tests/session.luau to a real server and compares what it then stores."""
    status, answer = ask(server, "/api/create-group", body=json.dumps({"name": "Test group", "member_names": MEMBERS}))
    if status != 201:
        sys.exit(f"::error::the server didn't create a group: {status} {answer}")
    token = json.loads(answer)["token"]
    played = luau("session", "Test group", token, server)
    if played.returncode != 0:
        sys.exit(f"::error::the session failed\n{played.stdout}{played.stderr}")
    wanted, bank, deposited = {}, {}, {}
    for line in played.stdout.splitlines():
        if "\t" not in line:
            continue
        method, url, sent_token, body = line.split("\t")
        assert url.startswith(server), url
        status, answer = ask("", url, sent_token, body or None)
        if status != 200:
            sys.exit(f"::error::the server refused {method} {url}: {status} {answer}\n{body}")
        if body:
            fields = json.loads(body)
            wanted.update(fields)
            if "bank" in fields:
                bank, deposited = pairs(fields["bank"]), {}
            for item, count in pairs(fields.get("deposited", [])).items():
                deposited[item] = deposited.get(item, 0) + count
    for item, count in deposited.items():
        bank[item] = bank.get(item, 0) + count
    wait_and_compare(server, token, wanted, bank)


def pairs(flat):
    return dict(zip(flat[::2], flat[1::2]))


def wait_and_compare(server, token, wanted, bank):
    ignored = {"name", "bank", "deposited", "shared_bank", "quiver", "interacting"}
    missing = {"bank", "deposited", "shared_bank", "interacting", "quests", "collection_log_v2"} - wanted.keys()
    assert not missing, f"the session never sent {missing}"
    problems = ["nothing was stored"]
    for _ in range(20):
        time.sleep(1)
        status, answer = ask(server, "/api/group/Test%20group/get-group-data?from_time=1970-01-01T00%3A00%3A00Z", token)
        assert status == 200, answer
        members = {member["name"]: member for member in json.loads(answer)}
        stored, shared = members[MEMBERS[0]], members.get("@SHARED", {})
        problems = [
            f"{key}: sent {str(value)[:200]}, stored {str(stored.get(key))[:200]}"
            for key, value in wanted.items()
            if key not in ignored and stored.get(key) != value
        ]
        if pairs(stored.get("bank") or []) != bank:
            problems.append(f"bank: wanted {bank}, stored {stored.get('bank')}")
        if shared.get("bank") != wanted["shared_bank"]:
            problems.append(f"shared_bank: sent {wanted['shared_bank']}, stored {shared.get('bank')}")
        fight = stored.get("interacting") or {}
        if any(fight.get(key) != value for key, value in wanted["interacting"].items()):
            problems.append(f"interacting: sent {wanted['interacting']}, stored {fight}")
        if not problems:
            print(f"The server stored everything it keeps: {', '.join(sorted(wanted.keys() - {'name', 'quiver'}))}.")
            return
    sys.exit("::error::the server stored something else\n" + "\n".join(problems))


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--server", help="address of a tracker server to test against, like http://127.0.0.1:5000")
    options = parser.parse_args()

    found = unittest.defaultTestLoader.discover(str(ROOT / "tests"))
    if not unittest.TextTestRunner().run(found).wasSuccessful():
        sys.exit(1)
    build()
    failed = []
    for path in sorted((ROOT / "tests").glob("test_*.luau")):
        result = luau(path.stem)
        ok = result.returncode == 0 and "Error" not in result.stderr
        print(f"{'ok    ' if ok else 'FAILED'} {path.stem}")
        if not ok:
            failed.append(path.stem)
            print(result.stdout + result.stderr)
    if failed:
        sys.exit(f"::error::failed: {', '.join(failed)}")
    if options.server:
        check_against(options.server.rstrip("/"))


if __name__ == "__main__":
    main()
