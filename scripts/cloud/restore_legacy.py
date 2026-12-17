"""Offline recovery from an authenticated Drive manifest and SHA-named objects.
Recovery-only subset of the 20261123-bd46e427b162 SQLite journal implementation.
Use a new private output directory. Never run recovered services or code.
"""

import argparse
import base64
import gzip
import hashlib
import json
import os
import re
import shutil
import sqlite3
import struct
import tarfile
import tempfile
from contextlib import closing
from pathlib import Path, PurePosixPath

BLOCK = 65536
MAGIC = b"WBBLK02\n"
HEADER = struct.Struct(">QI")
LIMIT = 64 * 1024**2


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def local_reserve(path):
    # This is a disposable, isolated Cloud copy, never the worker disk.
    if shutil.disk_usage(path).free < 1024**3:
        raise RuntimeError("insufficient free scratch space")


def wire(value):
    return (
        json.dumps(value, ensure_ascii=True, separators=(",", ":"), allow_nan=False)
        + "\n"
    ).encode()


def encode(value):
    if isinstance(value, bytes):
        return {"b": base64.b64encode(value).decode("ascii")}
    if isinstance(value, float):
        return {"f": value.hex()}
    return value


def decode(value):
    if isinstance(value, dict):
        if set(value) == {"b"}:
            return base64.b64decode(value["b"], validate=True)
        if set(value) == {"f"}:
            return float.fromhex(value["f"])
        raise ValueError("invalid_cell")
    if value is None or type(value) in (str, int):
        return value
    raise ValueError("invalid_cell")


def quote(name):
    return '"' + name.replace('"', '""') + '"'


def connect(path):
    return sqlite3.connect(
        Path(path).resolve().as_uri() + "?mode=ro", uri=True, timeout=2
    )


def schema(db):
    items = list(
        db.execute(
            "SELECT type,name,tbl_name,sql FROM sqlite_master WHERE sql IS NOT NULL AND name NOT LIKE 'sqlite_stat%' ORDER BY type,name"
        )
    )
    for kind, name, _, sql in items:
        if kind == "table":
            if "VIRTUAL TABLE" in sql.upper() or "WITHOUT ROWID" in sql.upper():
                raise ValueError("unsupported_table_kind:" + name)
            columns = list(db.execute("PRAGMA table_xinfo(" + quote(name) + ")"))
            if any(c[6] or c[1].lower() == "_rowid_" for c in columns):
                raise ValueError("unsupported_column:" + name)
    return {
        "objects": items,
        "user_version": db.execute("PRAGMA user_version").fetchone()[0],
        "application_id": db.execute("PRAGMA application_id").fetchone()[0],
    }


def tables(spec):
    return [x[1] for x in spec["objects"] if x[0] == "table"]


def stream(db, table):
    for row in db.execute(
        "SELECT _rowid_,* FROM " + quote(table) + " ORDER BY _rowid_"
    ):
        yield [row[0], [encode(v) for v in row[1:]]]


def logical_digest(path):
    with closing(connect(path)) as db:
        spec = schema(db)
        h = hashlib.sha256(wire(spec))
        counts = {}
        for table in tables(spec):
            h.update(wire(table))
            n = 0
            for row in stream(db, table):
                h.update(wire(row))
                n += 1
            counts[table] = n
        return {"sha256": h.hexdigest(), "rows": counts}


def validate(path):
    with closing(connect(path)) as db:
        if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise ValueError("integrity_failed")
        if db.execute("PRAGMA foreign_key_check").fetchone():
            raise ValueError("foreign_key_failed")


def settle_copy(path):
    """Derived files only: consolidate WAL before atomic rename of the main file."""
    with closing(sqlite3.connect(path)) as db:
        if db.execute("PRAGMA journal_mode=DELETE").fetchone()[0].lower() != "delete":
            raise ValueError("copy_journal_not_settled")


def apply(database, journal, expected, verify_parent=True, verify_result=True):
    """Only caller-created recovery copies may be passed. Rollback on any bad journal."""
    settle_copy(database)
    if verify_parent and logical_digest(database)["sha256"] != expected["before"]:
        raise ValueError("parent_digest_mismatch")
    with closing(sqlite3.connect(database)) as db, gzip.open(journal, "rb") as src:
        head = json.loads(src.readline(16 * 1024 * 1024))
        if head["format"] != "waterbe-row-journal-v1" or wire(head["schema"]) != wire(
            schema(db)
        ):
            raise ValueError("journal_schema_mismatch")
        allowed = set(tables(head["schema"]))
        count = 0
        column_map = {
            t: [x[1] for x in db.execute("PRAGMA table_info(" + quote(t) + ")")]
            for t in allowed
        }
        db.execute("PRAGMA foreign_keys=OFF")
        db.execute("BEGIN")
        try:
            triggers = [
                (x[1], x[3]) for x in head["schema"]["objects"] if x[0] == "trigger"
            ]
            for name, _ in triggers:
                db.execute("DROP TRIGGER " + quote(name))
            while line := src.readline(16 * 1024 * 1024):
                if not line.endswith(b"\n"):
                    raise ValueError("journal_line_limit")
                table, key, values = json.loads(line)
                if table not in allowed or type(key) != int:
                    raise ValueError("invalid_journal_key")
                if table != "sqlite_sequence":
                    db.execute(
                        "DELETE FROM " + quote(table) + " WHERE _rowid_=?", (key,)
                    )
                count += 1
            # Delete all changed keys before inserting, so UNIQUE values may swap.
            src.seek(0)
            src.readline()
            while line := src.readline(16 * 1024 * 1024):
                table, key, values = json.loads(line)
                if values is not None and table != "sqlite_sequence":
                    values = [decode(v) for v in values]
                    columns = column_map[table]
                    db.execute(
                        "INSERT INTO "
                        + quote(table)
                        + " (_rowid_,"
                        + ",".join(quote(c) for c in columns)
                        + ") VALUES ("
                        + ",".join("?" for _ in range(len(values) + 1))
                        + ")",
                        [key] + values,
                    )
            if head["sequences"] is not None:
                db.execute("DELETE FROM sqlite_sequence")
                for key, values in head["sequences"]:
                    db.execute(
                        "INSERT INTO sqlite_sequence(_rowid_,name,seq) VALUES(?,?,?)",
                        [key] + [decode(v) for v in values],
                    )
            for _, sql in triggers:
                db.execute(sql)
            if count != expected["changes"]:
                raise ValueError("journal_count_mismatch")
            if verify_result and db.execute("PRAGMA foreign_key_check").fetchone():
                raise ValueError("foreign_key_failed")
            db.commit()
        except BaseException:
            db.rollback()
            raise
    if not verify_result:
        return None
    actual = logical_digest(database)
    if actual["sha256"] != expected["after"] or actual["rows"] != expected["rows"]:
        raise ValueError("restored_logical_digest_mismatch")
    validate(database)
    return actual


def integrity(path):
    with closing(
        sqlite3.connect(
            Path(path).resolve().as_uri() + "?mode=ro&immutable=1", uri=True
        )
    ) as db:
        if db.execute("PRAGMA integrity_check").fetchall() != [("ok",)]:
            raise RuntimeError("restore_integrity_failed")


def restore_database(desc, output, resolve):
    """Restore to a NEW path only; validate all inputs and final bytes before rename."""
    output = Path(output)
    if output.exists() or output.is_symlink():
        raise RuntimeError("restore_target_exists")
    base = desc["base"]
    base_path = resolve(base)
    if digest(base_path) != base["sha256"]:
        raise RuntimeError("base_checksum_mismatch")
    fd, tmpname = tempfile.mkstemp(prefix=".restore-", dir=output.parent)
    os.close(fd)
    tmp = Path(tmpname)
    try:
        h = hashlib.sha256()
        with gzip.open(base_path, "rb") as src, tmp.open("wb") as dst:
            count = 0
            while data := src.read(1024 * 1024):
                dst.write(data)
                h.update(data)
                count += len(data)
                if count % (64 * 1024 * 1024) == 0:
                    local_reserve(output.parent)
        if h.hexdigest() != base["restored_sha256"]:
            raise RuntimeError("base_restore_checksum_mismatch")
        size = desc.get("size")
        if size is None:
            size = tmp.stat().st_size
        if not isinstance(size, int) or size < 0:
            raise RuntimeError("invalid_database_size")
        nblocks = (size + BLOCK - 1) // BLOCK
        mapping = desc["blocks"]
        if any(
            not str(i).isdigit() or str(int(i)) != i or int(i) >= nblocks
            for i in mapping
        ):
            raise RuntimeError("invalid_block_index")
        if set(mapping.values()) != set(desc["packs"]):
            raise RuntimeError("pack_reference_mismatch")
        applied = set()
        with tmp.open("r+b") as dst:
            for sha, entry in desc["packs"].items():
                pack = resolve(entry)
                if sha != entry["sha256"] or digest(pack) != sha:
                    raise RuntimeError("pack_checksum_mismatch")
                with gzip.open(pack, "rb") as src:
                    if src.read(len(MAGIC)) != MAGIC:
                        raise RuntimeError("invalid_pack_magic")
                    seen = set()
                    while header := src.read(HEADER.size):
                        if len(header) != HEADER.size:
                            raise RuntimeError("truncated_pack_header")
                        idx, length = HEADER.unpack(header)
                        if length < 1 or length > BLOCK or idx in seen:
                            raise RuntimeError("invalid_pack_record")
                        seen.add(idx)
                        data = src.read(length)
                        if len(data) != length:
                            raise RuntimeError("truncated_pack_block")
                        key = str(idx)
                        if mapping.get(key) == sha:
                            if length != min(BLOCK, size - idx * BLOCK):
                                raise RuntimeError("block_size_mismatch")
                            dst.seek(idx * BLOCK)
                            dst.write(data)
                            applied.add(key)
            if applied != set(mapping):
                raise RuntimeError("missing_referenced_block")
            dst.truncate(size)
            dst.flush()
            os.fsync(dst.fileno())
        if digest(tmp) != desc["restored_sha256"]:
            raise RuntimeError("restore_checksum_mismatch")
        integrity(tmp)
        # Link is atomic and refuses a concurrently created destination.
        os.link(tmp, output)
    finally:
        tmp.unlink(missing_ok=True)


def safe(name):
    p = PurePosixPath(name)
    if p.is_absolute() or ".." in p.parts or "\\" in name or ":" in name or not p.parts:
        raise ValueError("unsafe_recovery_path")
    return str(p)


def members(path):
    with tarfile.open(path, "r|gz") as archive:
        seen = set()
        for member in archive:
            if member.isdir():
                continue
            name = safe(member.name)
            if not member.isfile() or member.size > LIMIT or name in seen:
                raise ValueError("unsupported_recovery_member")
            seen.add(name)
            with archive.extractfile(member) as stream:
                data = stream.read(LIMIT + 1)
            if len(data) != member.size:
                raise ValueError("recovery_size_mismatch")
            yield name, data, member.mode


def recovery_files(desc, output, cloud):
    output = Path(output)
    if output.exists():
        raise ValueError("recovery_directory_exists")
    output.mkdir(mode=0o700)
    done = set()
    for oid, entry in desc["objects"].items():
        if oid != entry["sha256"]:
            raise ValueError("recovery_object_mismatch")
        for name, data, mode in members(cloud.fetch(entry)):
            expected = desc["files"].get(name)
            if expected is None or expected["object_sha256"] != oid:
                continue
            if {
                "sha256": hashlib.sha256(data).hexdigest(),
                "size": len(data),
                "mode": mode,
            } != {k: expected[k] for k in ("sha256", "size", "mode")}:
                raise ValueError("recovery_file_mismatch")
            p = output / name
            p.parent.mkdir(parents=True, exist_ok=True)
            with p.open("xb") as f:
                f.write(data)
            p.chmod(mode & 0o777)
            done.add(name)
    if done != set(desc["files"]):
        raise ValueError("missing_recovery_file")
    return len(done)


def restore_one(desc, target, cloud):
    restore_database(desc["base"], target, cloud.fetch)
    previous = None
    for item in desc["journals"]:
        if previous is not None and previous != item["delta"]["before"]:
            raise RuntimeError("journal_chain_mismatch")
        # Object hashes, immutable base SHA, and journal continuity are checked.
        # Verify the entire reconstructed logical DB once, after all journals.
        apply(
            target,
            cloud.fetch(item["object"]),
            item["delta"],
            verify_parent=False,
            verify_result=False,
        )
        previous = item["delta"]["after"]
    result = logical_digest(target)
    if result["sha256"] != desc["logical_sha256"]:
        raise RuntimeError("restore_digest_mismatch")
    validate(target)
    return result


class Cache:
    def __init__(self, root):
        self.root = root

    def fetch(self, entry):
        sha = entry["sha256"]
        if not re.fullmatch("[a-f0-9]{64}", sha):
            raise ValueError("bad object digest")
        p = self.root / sha
        if not p.exists():
            name = entry["name"]
            if Path(name).name != name or name in ("", ".", ".."):
                raise ValueError("invalid Drive object name")
            p = self.root / name
        if p.is_symlink() or p.stat().st_size != entry["bytes"] or digest(p) != sha:
            raise ValueError("object mismatch")
        return p


def load_manifest(root, sha):
    if not re.fullmatch("[a-f0-9]{64}", sha):
        raise ValueError("invalid digest")
    path = root / "manifest"
    if not path.exists():
        path = root / ("row-manifest-" + sha + ".json")
    if path.is_symlink():
        raise ValueError("invalid manifest path")
    if digest(path) != sha:
        raise ValueError("manifest mismatch")
    doc = json.loads(path.read_bytes())
    if doc["format"] != "waterbe-row-backup-v1" or len(doc["databases"]) != 12:
        raise ValueError("wrong scope")
    return doc


def restore_item(root, doc, name, output):
    if Path(name).name != name or name in ("", ".", ".."):
        raise ValueError("invalid name")
    if name == "recovery":
        return {"files": recovery_files(doc["recovery"], output / name, Cache(root))}
    result = restore_one(doc["databases"][name], output / name, Cache(root))
    journals = doc["databases"][name]["journals"]
    if journals and result["rows"] != journals[-1]["delta"]["rows"]:
        raise ValueError("row count mismatch")
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("root", type=Path)
    parser.add_argument("sha256")
    parser.add_argument("output", type=Path)
    parser.add_argument("--only")
    parser.add_argument("--verify-only", action="store_true")
    a = parser.parse_args()
    os.umask(0o077)
    doc = load_manifest(a.root, a.sha256)
    a.output.mkdir(mode=0o700, exist_ok=False)
    names = [a.only] if a.only else [*doc["databases"], "recovery"]
    for name in names:
        if a.verify_only:
            with tempfile.TemporaryDirectory(dir=a.output) as tmp:
                result = restore_item(a.root, doc, name, Path(tmp))
        else:
            result = restore_item(a.root, doc, name, a.output)
        with (a.output / (name + ".verified.json")).open("x") as f:
            json.dump(result, f)
        print(name, "verified", flush=True)


if __name__ == "__main__":
    main()
