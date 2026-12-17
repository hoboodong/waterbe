"""Shared compatibility check. Edit in waterbe, copy unchanged to both consumers.

Only read data from peers. Never import code from their working trees or main.
"""
import argparse
import ast
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
PROJECTS = ("waterbe", "cascl5200", "seacode_new")
STORES = {"mapo": "mapo2", "mia": "mia2", "mooner": "mooner2",
          "wangsimni": "wangsim2", "wolgye": "wolgye2"}
# Canonical JSON, including all text read fixtures, from cascl5200/contracts.
CONTRACT = "e26d7e0c87adccc6dc4fee0024821e8f894fef3e623a5d00806f38963770c3c5"
CHECKER = "scripts/check_waterbe.py"


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def git(root, *args):
    result = subprocess.run(["git", "-C", str(root), *args], capture_output=True,
                            timeout=60, env={**os.environ, "GIT_TERMINAL_PROMPT": "0"})
    require(result.returncode == 0, f"{root.name}: git {args[0]} failed")
    return result.stdout.decode("utf-8").strip()


def roots(project, root=ROOT):
    return {name: root if name == project else
            Path(os.environ.get(name.upper() + "_REPO", root.parent / name)).resolve()
            for name in PROJECTS}


def check_waterbe(read):
    edge = read("supabase/functions/waterbe-mcp/index.ts")
    match = re.search(r"^const stores\s*=\s*(\[[^\]]+\])\s*as const", edge, re.M)
    require(match and sorted(json.loads(match[1])) == sorted(STORES), "MCP store IDs")
    ops = json.loads(read("config/api_catalog.json"))["operations"]
    expected = {"system.check": "read", "history.status": "read", "backup.status": "read",
                "scale.day.read": "read", "scale.collect": "collect",
                "scale.product.change": "write", "scale.text.change": "write"}
    for name, effect in expected.items():
        matches = [op["effect"] for op in ops if op["id"] == name]
        require(matches == [effect], "API effect: " + name)


def check_cas(read):
    records = json.loads(read("config/stores.json"))["stores"]
    require(sorted(row["id"] for row in records if row["enabled"]) == sorted(STORES.values()),
            "CASPi enabled stores")
    require(all(row["hostname"] == row["id"] and row["department"] == 1
                for row in records if row["enabled"]), "CASPi hostname or department")
    tree = ast.parse(read("scale-data/tools/caspi_bluetooth.py"))
    values = {node.targets[0].id: ast.literal_eval(node.value) for node in tree.body
              if isinstance(node, ast.Assign) and isinstance(node.targets[0], ast.Name)
              and node.targets[0].id in ("PROTOCOL_VERSION", "ALLOWED_COMMANDS")}
    require(values["PROTOCOL_VERSION"] == 1, "CASPi protocol version")
    return values["ALLOWED_COMMANDS"]


def check_app(read):
    domain = "lib/features/caspi/domain/"
    config = read(domain + "caspi_store_config.dart")
    entries = re.findall(r"'(\w+)'\s*:\s*CaspiStoreConfig\(\s*appStoreId:\s*'(\w+)',"
                         r"\s*caspiStoreId:\s*'(\w+)'\s*,?\s*\)", config)
    require(sorted(entries) == sorted((k, k, v) for k, v in STORES.items()),
            "SeaCode store mapping")
    require(re.search(r"this\.department\s*=\s*1\s*,", config), "SeaCode department")
    models = read(domain + "caspi_models.dart")
    return re.findall(r"^\s*CaspiCommand\.\w+\s*=>\s*'(\w+)'", models, re.M)


def validate(name, read):
    require(read(CHECKER).strip() == Path(__file__).read_text(encoding="utf-8").strip(),
            "checker differs from Waterbe, review all three copies")
    if name == "waterbe":
        return check_waterbe(read)
    cas = name == "cascl5200"
    fixture = json.loads(read(("contracts/" if cas else "test/fixtures/") + "caspi-v1.json"))
    digest = hashlib.sha256(json.dumps(fixture, sort_keys=True, separators=(",", ":")).encode())
    require(digest.hexdigest() == CONTRACT, f"{name}: caspi-v1.json mismatch")
    commands = check_cas(read) if cas else check_app(read)
    require(sorted(commands) == sorted(fixture["commands"]), f"{name}: command list mismatch")


def fetch_main(repo):
    git(repo, "fetch", "--quiet", "origin", "refs/heads/main:refs/remotes/origin/main")
    return git(repo, "rev-parse", "refs/remotes/origin/main")


def check(project, mode="workspace", root=ROOT):
    checked = {}
    for name, repo in roots(project, root).items():
        if mode == "local" and name != project:
            continue
        if mode == "release":
            main = fetch_main(repo)
            sha = main
            if name == project:
                sha = git(repo, "rev-parse", "HEAD")
                git(repo, "merge-base", "--is-ancestor", main, sha)
                require(not git(repo, "status", "--porcelain", "--untracked-files=all",
                                "--", CHECKER), "uncommitted checker")
            validate(name, lambda path: git(repo, "show", f"{sha}:{path}"))
            checked[name] = sha
        else:
            validate(name, lambda path: (repo / path).read_text(encoding="utf-8"))
            checked[name] = "working_tree"
    return {"checked": checked, "scope": mode, "stores": len(STORES),
            "contract_sha256": CONTRACT, "live_verified": False}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", choices=PROJECTS, required=True)
    parser.add_argument("--mode", choices=("local", "workspace", "release"), default="workspace")
    args = parser.parse_args()
    try:
        print(json.dumps(check(args.project, args.mode)))
    except (OSError, ValueError, TypeError, KeyError, SyntaxError, subprocess.SubprocessError) as exc:
        print(f"Compatibility check failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
