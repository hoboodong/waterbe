"""Publish a main-branch compatibility result bound to a short-lived GitHub OIDC token."""
import hashlib
import json
import os
from pathlib import Path
import sys
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

ENDPOINT = "https://uvlmxspvgaagqaisdvhj.supabase.co/functions/v1/waterbe-guard/ci"


def attestation(passed):
    # check_waterbe.py pins the JSON contract, store map, command and API checks.
    # The fingerprint identifies the exact validator that passed on this revision.
    validator = Path(__file__).with_name("check_waterbe.py").read_bytes().replace(b"\r\n", b"\n")
    return json.dumps({"fingerprint": hashlib.sha256(validator).hexdigest(),
                       "passed": passed}, separators=(",", ":")).encode()


def submit(body):
    audience = "waterbe-check-v1-" + hashlib.sha256(body).hexdigest()
    url = os.environ["ACTIONS_ID_TOKEN_REQUEST_URL"]
    url += ("&" if "?" in url else "?") + urlencode({"audience": audience})
    request = Request(url, headers={
        "Authorization": "Bearer " + os.environ["ACTIONS_ID_TOKEN_REQUEST_TOKEN"]})
    with urlopen(request, timeout=15) as response:
        jwt = json.load(response)["value"]
    request = Request(ENDPOINT, body, headers={"Authorization": "Bearer " + jwt,
                                               "Content-Type": "application/json"})
    with urlopen(request, timeout=20) as response:
        return json.load(response)["matched"] is True


def main():
    if os.getenv("GITHUB_REF") != "refs/heads/main" or os.getenv("GITHUB_EVENT_NAME") not in (
            "push", "schedule", "workflow_dispatch"):
        return 1
    body = attestation(os.environ["LOCAL_RESULT"] == "success")
    for attempt in range(3):
        try:
            if submit(body):
                print("All three main branches passed the same Waterbe compatibility checks.")
                return 0
        except HTTPError as error:
            if error.code == 409:
                print("The three current project checks are incomplete, stale or inconsistent.")
                return 1
            print("Guard HTTP status", error.code)
        except (URLError, TimeoutError, ValueError, KeyError):
            print("Unable to verify the compatibility receipt.")
        if attempt < 2:
            time.sleep(5)
    return 1


if __name__ == "__main__":
    sys.exit(main())
