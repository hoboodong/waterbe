"""Build an offline store_tasks.py candidate. Never install or restart a service."""
from hashlib import sha256
from pathlib import Path
import sys

BASE = '3d8d2ce69000ad57f22784cab16e083491e23fa4a01ff24d8f8c1fb2d0518725'


def scan(kind, stamp, *, cli, require, sha, canon, snapshot, store):
    import base64
    import uuid

    # Executed inside store_tasks, whose cli checks the operation, store,
    # command, origin and receipt digest before returning even a failed read.
    require(kind in ("ingredient", "advertising"))
    entries = []
    verified = 0
    for number in range(1, 11):
        r = cli(dict(type="request", protocol_version=1, store_id=store,
                     operation_id=str(uuid.uuid4()), command="read_text",
                     text_type=kind, text_number=number, origin="central_remote"))
        if (kind == "ingredient" and r["status"] == "failed"
                and r.get("error_code") == "text_absence_not_verified"
                and r.get("result") is None):
            # There is no payload, text or verified BCC. Old servers must
            # reject this marker, never translate it to a missing record.
            entries.append(dict(number=number, presence="unverified",
                                error_code=r["error_code"], receipt_hash=r["receipt_hash"]))
            continue
        require(r["status"] == "succeeded")
        v = r["result"]
        require(v["text_type"] == kind and v["text_number"] == number)
        raw = base64.b64decode(v["payload_base64"], validate=True)
        require(v["payload_sha256"] == sha(raw))
        if v["exists"] is True:
            require(v["bcc_valid"] is True and v["bcc"] == snapshot._xor_bcc(raw))
        else:
            require(v["exists"] is False and v["error_code"] == "0x99")
        entries.append(dict(number=number, content=v.get("text") if v["exists"] else None,
                            presence=("value" if v.get("text") else "empty") if v["exists"] else "missing",
                            payload_sha256=sha(raw), bcc=v["bcc"] if v["exists"] else 0))
        verified += 1
    require(verified > 0)
    return dict(pi=store, entries=entries, snapshot_hash=sha(canon(entries)),
                text_type=kind, captured_at=stamp)


def replacement():
    import inspect
    return inspect.getsource(scan).encode() + b"""
def text_snapshot(kind, stamp):
    return scan(kind, stamp, cli=cli, require=require, sha=sha, canon=canon,
                snapshot=snapshot, store=PI)

"""


def build(source):
    if sha256(source).hexdigest() != BASE:
        raise ValueError("unexpected store service revision")
    start = source.index(b'def text_snapshot(')
    end = source.index(b'def records(', start)
    candidate = source[:start] + replacement() + source[end:]
    compile(candidate, 'store_tasks.py', 'exec')
    return candidate


if __name__ == '__main__':
    original, output = map(Path, sys.argv[1:])
    data = build(original.read_bytes())
    with output.open('xb') as f:
        f.write(data)
    print(sha256(data).hexdigest())
