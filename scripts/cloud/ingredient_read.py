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
    import re
    upper = 1000 if kind == "ingredient" else 99
    for number in range(1, 11):
        r = cli(dict(type="request", protocol_version=1, store_id=store,
                     operation_id=str(uuid.uuid4()), command="read_text",
                     text_type=kind, text_number=number, origin="central_remote"))
        if r["status"] == "failed" and r.get("result") is None:
            code = r.get("error_code")
            require(code in ("text_unknown_data_e95", "text_next_number"))
            require(re.fullmatch("[0-9a-f]{64}", r["receipt_hash"]))
            marker = dict(number=number, presence="unverified", error_code=code,
                          receipt_hash=r["receipt_hash"])
            if code == "text_next_number":
                evidence = r["text_evidence"]
                returned = evidence["response_number"]
                require(evidence["text_type"] == kind and evidence["text_number"] == number)
                require(type(returned) is int and number < returned <= upper)
                require(re.fullmatch("[0-9a-f]{64}", evidence["payload_sha256"]))
                marker.update(response_number=returned, observed_sha256=evidence["payload_sha256"])
            entries.append(marker)
            continue
        require(r["status"] == "succeeded")
        v = r["result"]
        require(v["text_type"] == kind and v["text_number"] == number)
        raw = base64.b64decode(v["payload_base64"], validate=True)
        require(v["payload_sha256"] == sha(raw))
        if v["exists"] is True:
            require(type(v.get("response_number")) is int and v["response_number"] == number)
            require(v["bcc_valid"] is True and v["bcc"] == snapshot._xor_bcc(raw))
        else:
            require(v["exists"] is False and v["error_code"] == "0x99")
            require(raw.rstrip(b"\r\n") == (b"R31:E99" if kind == "ingredient" else b"R21:E99"))
        entries.append(dict(number=number, response_number=v.get("response_number"), content=v.get("text") if v["exists"] else None,
                            presence=("value" if v.get("text") else "empty") if v["exists"] else "missing",
                            payload_sha256=sha(raw), bcc=v["bcc"] if v["exists"] else 0))
    # A scan with only unknown data has no usable evidence. A consistent
    # next-record response for every slot can invalidate legacy mislabelling.
    if all(e["presence"] == "unverified" for e in entries):
        require(all(e["error_code"] == "text_next_number" for e in entries))
        require(len({(e["response_number"], e["observed_sha256"]) for e in entries}) == 1)
    return dict(pi=store, text_identity_version=2, entries=entries, snapshot_hash=sha(canon(entries)),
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
