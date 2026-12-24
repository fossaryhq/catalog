#!/usr/bin/env python3
"""Drive Homebox for smoke-test.sh: seed, closed, gone, verify."""
import json
import sys
import urllib.error
import urllib.parse
import urllib.request

EMAIL = "smoke@example.com"
MARKER = "Fossary smoke marker"


def call(base, path, body=None, token=None, expect=(200, 201, 204)):
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(base + "/api/v1" + path, data=data)
    request.add_header("Content-Type", "application/json")

    if token:
        request.add_header("Authorization", token)

    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            status, raw = response.status, response.read()
    except urllib.error.HTTPError as error:
        status, raw = error.code, error.read()

    if status not in expect:
        raise SystemExit(f"{path}: HTTP {status}: {raw[:300]!r}")

    return status, json.loads(raw) if raw else {}


def register(base, email, password, expect):
    call(base, "/users/register",
         {"email": email, "name": "Smoke", "password": password, "token": ""}, expect=expect)


def token(base, password):
    return call(base, "/users/login", {"username": EMAIL, "password": password})[1]["token"]


def marker_count(base, password):
    query = urllib.parse.urlencode({"q": MARKER})
    return call(base, f"/entities?{query}", token=token(base, password))[1]["total"]


def main():
    base, step, password = sys.argv[1:4]

    if step == "seed":
        register(base, EMAIL, password, expect=(204,))
        session = token(base, password)
        types = call(base, "/entity-types", token=session)[1]
        item_type = next(entry["id"] for entry in types if not entry["isLocation"])
        call(base, "/entities", {"name": MARKER, "quantity": 1, "entityTypeId": item_type}, token=session)
        assert marker_count(base, password) == 1
    elif step == "closed":
        register(base, "visitor@example.com", password, expect=(403,))
        assert marker_count(base, password) == 1
    elif step == "gone":
        call(base, "/users/login", {"username": EMAIL, "password": password}, expect=(401, 500))
    elif step == "verify":
        assert marker_count(base, password) == 1
    else:
        raise SystemExit(f"Unknown step: {step}")


if __name__ == "__main__":
    main()
