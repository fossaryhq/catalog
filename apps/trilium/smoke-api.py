#!/usr/bin/env python3
"""Drive Trilium for smoke-test.sh: seed, gone, verify."""
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

MARKER = "Fossary smoke marker"


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


opener = urllib.request.build_opener(NoRedirect)


def call(base, path, body=None, form=None, token=None, expect=(200, 201, 204)):
    data = None
    request_type = "application/json"

    if body is not None:
        data = json.dumps(body).encode()

    if form is not None:
        data = urllib.parse.urlencode(form).encode()
        request_type = "application/x-www-form-urlencoded"

    request = urllib.request.Request(base + path, data=data)
    request.add_header("Content-Type", request_type)

    if token:
        request.add_header("Authorization", token)

    try:
        with opener.open(request, timeout=30) as response:
            status, raw = response.status, response.read()
    except urllib.error.HTTPError as error:
        status, raw = error.code, error.read()

    if status not in expect:
        raise SystemExit(f"{path}: HTTP {status}: {raw[:300]!r}")

    return status, raw


def status(base):
    return json.loads(call(base, "/api/setup/status")[1])


def token(base, password, expect=(200, 201)):
    code, raw = call(base, "/etapi/auth/login", {"password": password}, expect=expect)
    return json.loads(raw)["authToken"] if code in (200, 201) else None


def marker_count(base, password):
    query = urllib.parse.urlencode({"search": f'note.title = "{MARKER}"'})
    raw = call(base, f"/etapi/notes?{query}", token=token(base, password))[1]
    return len(json.loads(raw)["results"])


def main():
    base, step, password = sys.argv[1:4]

    if step == "seed":
        assert not status(base)["isInitialized"], "a fresh volume must not have a database"
        call(base, "/api/setup/new-document?skipDemoDb", {"locale": "en"})

        for _ in range(60):
            if status(base)["isInitialized"]:
                break

            time.sleep(2)

        call(base, "/set-password", form={"password1": password, "password2": password}, expect=(302,))
        # A second visitor cannot replace the password.
        call(base, "/set-password", form={"password1": "other-pass", "password2": "other-pass"}, expect=(302, 403, 404))
        token(base, "other-pass", expect=(401,))
        call(base, "/etapi/create-note",
             {"parentNoteId": "root", "title": MARKER, "type": "text", "content": "<p>kept</p>"},
             token=token(base, password))
        assert marker_count(base, password) == 1
    elif step == "gone":
        assert not status(base)["isInitialized"], "removing the volume must remove the database"
    elif step == "verify":
        assert marker_count(base, password) == 1
    else:
        raise SystemExit(f"Unknown step: {step}")


if __name__ == "__main__":
    main()
