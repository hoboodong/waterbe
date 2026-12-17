"""Repository state, compatibility and optional read-only Waterbe observations."""
import argparse
from datetime import datetime, timezone
import json
from pathlib import Path
import subprocess
import sys

from check_waterbe import STORES, check, fetch_main, git, require, roots

ROOT = Path(__file__).resolve().parents[1]


def repository(repo, refresh):
    main = fetch_main(repo) if refresh else git(repo, "rev-parse", "origin/main")
    ahead, behind = git(repo, "rev-list", "--left-right", "--count", "HEAD..." + main).split()
    return {"head": git(repo, "rev-parse", "HEAD"), "main": main,
            "ahead": int(ahead), "behind": int(behind),
            "changes": len(git(repo, "status", "--porcelain").splitlines())}


def summarize(op, result):
    require(result["operation"] == op and result["source"] == "supabase"
            and result["status"] == "available", "unavailable")
    data = result["data"]
    if op == "system.check":
        require(sorted(x["store_id"] for x in data) == sorted(STORES), "incomplete store set")
        return {"stores": {x["store_id"]: {"last_seen": x["last_seen"],
                                            "stale": x["stale"], "mode": x["mode"]}
                           for x in data}}
    if op == "history.status":
        require(len(data) == 1, "missing history")
        return {k: data[0][k] for k in ("live", "monitored_at", "monitor_ok", "stale")}
    archives, streams = data["archives"], data["streams"]
    require(sorted(x["store_id"] for x in archives) == sorted(STORES)
            and len({x["stream"] for x in streams}) == 4, "incomplete backup set")
    return {**{k: data[k] for k in ("enabled", "monitor_at", "monitor_ok", "last_scheduler_check",
                                     "unmirrored_sales_sources", "unsuccessful_attempts_24h")},
            "pending": sum(x["pending"] for x in archives),
            "gaps": sum(x["gaps"] for x in archives + streams)}


def observe(op):
    # No raw responses, credentials or error bodies in the combined report.
    process = subprocess.run([sys.executable, str(ROOT / "scripts/cloud/waterbe_cloud.py"), op],
                             timeout=40, capture_output=True, check=True)
    return summarize(op, json.loads(process.stdout))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--refresh", action="store_true", help="fetch each origin/main")
    parser.add_argument("--live", action="store_true", help="query store, history and backup metadata")
    args = parser.parse_args()
    report = {"started_utc": datetime.now(timezone.utc).isoformat(),
              "main_source": "fetch" if args.refresh else "cached", "projects": {},
              "observations": {} if args.live else None}
    errors = []

    def collect(key, target, function, *params):
        try:
            target[key] = function(*params)
        except (KeyError, ValueError, TypeError, OSError, SyntaxError,
                subprocess.SubprocessError) as error:
            target[key] = {"unverified": type(error).__name__}
            errors.append(key)

    for name, repo in roots("waterbe").items():
        collect(name, report["projects"], repository, repo, args.refresh)
    collect("compatibility", report, check, "waterbe")
    if args.live:
        for op in ("system.check", "history.status", "backup.status"):
            collect(op, report["observations"], observe, op)
    report["unverified"] = errors
    print(json.dumps(report, indent=2))
    return int(bool(errors))


if __name__ == "__main__":
    sys.exit(main())
