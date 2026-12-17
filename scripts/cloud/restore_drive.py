"""Validate selected immutable Drive packs and recover their records to a new SQLite file.
Named inputs are indexed by a separately authenticated manifest. This extracts
only the selected packs, never assumes they constitute a complete database.
"""

import argparse
import gzip
import hashlib
import json
import os
import sqlite3
from contextlib import closing
from pathlib import Path

STORES = {
    "mapo": "mapo2",
    "wangsimni": "wangsim2",
    "mia": "mia2",
    "wolgye": "wolgye2",
    "mooner": "mooner2",
}
STREAMS = {"baseline", "history", "namseon", "daeyoung"}


def require(ok):
    if not ok:
        raise ValueError("Drive archive verification failed")


def check(data, sha):
    require(hashlib.sha256(data).hexdigest() == sha)


def records(name, data, anchor):
    check(data, anchor["sha256"])
    if name in STREAMS:
        raw = gzip.decompress(data)
        check(raw, anchor["content_sha"])
        m = json.loads(raw)
        require(
            m["format"] == "waterbe-ops-v1"
            and m["stream"] == name
            and m["items"] == anchor["items"] == len(m["rows"])
        )
        for item in m["rows"]:
            if name in ("baseline", "history"):
                require("body" in item and "received_at" in item)
                yield name, str(item["sequence"]), item
            else:
                src = item["source"]
                require(src["row_count"] == len(item["rows"]))
                require(
                    all(row["source_file_id"] == src["file_id"] for row in item["rows"])
                )
                yield name, src["file_id"], item
        return
    head, rest = data.split(b"\n", 1)
    m = json.loads(head)
    require(m["version"] == 1)
    found = False
    for entry in m["pages"]:
        length = entry["bytes"]
        require(0 < length <= len(rest))
        page, rest = rest[:length], rest[length:]
        check(page, entry["digest"])
        parsed = json.loads(gzip.decompress(page))
        require(
            parsed["version"] == 1
            and parsed["pi"] == STORES[entry["store_id"]]
            and parsed["parent"] == entry["parent"]
        )
        require(set(parsed["before"]) == set(parsed["items"]) == set(parsed["after"]))
        if (
            entry["store_id"] == name
            and entry["digest"] == anchor["digest"]
            and entry["seq"] == anchor["seq"]
        ):
            require(not found)
            found = True
            yield name, str(entry["seq"]), parsed
    require(found and not rest)


def restore(root, output):
    manifest = json.loads((root / "anchors.json").read_bytes())
    require(set(manifest) == STREAMS | set(STORES))
    with output.open("xb"):
        pass
    with closing(sqlite3.connect(output)) as db, db:
        db.execute(
            "create table recovered(source text, item text, payload text not null,primary key(source,item))"
        )
        for name, anchor in manifest.items():
            require(not (root / name).is_symlink())
            for source, key, value in records(name, (root / name).read_bytes(), anchor):
                db.execute(
                    "insert into recovered values(?,?,?)",
                    (source, key, json.dumps(value, ensure_ascii=False)),
                )
        require(db.execute("pragma integrity_check").fetchall() == [("ok",)])
    with closing(
        sqlite3.connect(output.resolve().as_uri() + "?mode=ro", uri=True)
    ) as db:
        for name, anchor in manifest.items():
            count = 0
            for source, key, value in records(name, (root / name).read_bytes(), anchor):
                row = db.execute(
                    "select payload from recovered where source=? and item=?",
                    (source, key),
                ).fetchone()
                require(row and json.loads(row[0]) == value)
                count += 1
            print(name, count, "verified")


if __name__ == "__main__":
    os.umask(0o077)
    p = argparse.ArgumentParser()
    p.add_argument("root", type=Path)
    p.add_argument("output", type=Path)
    args = p.parse_args()
    restore(args.root, args.output)
