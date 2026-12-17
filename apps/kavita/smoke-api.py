#!/usr/bin/env python3
"""Application-level checks and demo media for the Kavita smoke test."""

import json
import os
import secrets
import struct
import sys
import time
import urllib.error
import urllib.request
import zipfile
import zlib


def request(method, url, payload=None, token=None):
    headers = {"Accept": "application/json"}
    data = None
    if payload is not None:
        data = json.dumps(payload).encode("utf-8")
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            return response.status, response.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode("utf-8", "replace")


def png(width, height, rgb):
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    row = b"\x00" + bytes(rgb) * width
    raw = row * height
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )


def create_fixture(library_dir):
    series_dir = os.path.join(library_dir, "comics", "Smoke Series")
    os.makedirs(series_dir, exist_ok=True)
    comic_info = """<?xml version="1.0" encoding="utf-8"?>
<ComicInfo>
  <Series>Smoke Series</Series>
  <Title>Smoke Test Issue</Title>
  <Number>1</Number>
  <Volume>1</Volume>
  <Summary>Original fixture for the Fossary smoke test.</Summary>
  <Writer>Fossary</Writer>
  <Publisher>Fossary</Publisher>
  <Genre>Test</Genre>
  <Year>2026</Year>
  <LanguageISO>en</LanguageISO>
</ComicInfo>
"""
    path = os.path.join(series_dir, "Smoke Series v01.cbz")
    with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED) as archive:
        archive.writestr("ComicInfo.xml", comic_info)
        archive.writestr("001.png", png(320, 480, (45, 49, 66)))
        archive.writestr("002.png", png(320, 480, (247, 241, 227)))
    print(f"fixture written: {path}")


def login(base, username, password):
    status, body = request("POST", base + "/api/Account/login", {"username": username, "password": password})
    if status != 200:
        raise SystemExit(f"login failed with HTTP {status}: {body[:200]}")
    return json.loads(body)["token"]


def series_present(base, token, name, timeout=90):
    deadline = time.time() + timeout
    while time.time() < deadline:
        status, body = request("POST", base + "/api/Series/recently-updated-series", {}, token)
        if status == 200:
            rows = json.loads(body)
            if any(row.get("seriesName") == name for row in rows):
                return True
        time.sleep(2)
    return False


def seed(base, state_path):
    username = "fossary"
    password = secrets.token_hex(24)
    status, body = request("POST", base + "/api/Account/register", {"username": username, "password": password, "email": ""})
    if status != 200:
        raise SystemExit(f"first admin registration failed with HTTP {status}: {body[:200]}")
    second_password = secrets.token_hex(24)
    status, body = request("POST", base + "/api/Account/register", {"username": "second", "password": second_password, "email": ""})
    if status == 200:
        raise SystemExit("a second public admin registration was accepted")
    token = login(base, username, password)
    library = {
        "id": 0,
        "name": "Comics",
        "type": 1,
        "folders": ["/library/comics"],
        "folderWatchMode": 0,
        "includeInDashboard": True,
        "includeInRecommended": True,
        "includeInSearch": True,
        "manageCollections": False,
        "manageReadingLists": False,
        "allowScrobbling": False,
        "allowMetadataMatching": False,
        "enableMetadata": True,
        "removePrefixForSortName": False,
        "inheritWebLinksFromFirstChapter": False,
        "defaultLanguage": "en",
        "metadataProvider": 4,
        "fileGroupTypes": [1],
        "excludePatterns": [],
    }
    status, body = request("POST", base + "/api/Library/create", library, token)
    if status != 200:
        raise SystemExit(f"library creation failed with HTTP {status}: {body[:200]}")
    created = json.loads(body)
    if not series_present(base, token, "Smoke Series"):
        raise SystemExit("the scanner never reported the Smoke Series fixture")
    with open(state_path, "w", encoding="utf-8") as state:
        json.dump({"username": username, "password": password, "library_id": created["id"]}, state)
    os.chmod(state_path, 0o600)
    print("first admin, closed second registration, library and scanned series verified")


def gone(base, state_path):
    status, body = request("GET", base + "/api/admin/exists")
    if status != 200 or body.strip().lower() != "false":
        raise SystemExit(f"fresh volume still reports an admin: HTTP {status} body {body[:100]}")
    with open(state_path, encoding="utf-8") as state:
        saved = json.load(state)
    status, _ = request("POST", base + "/api/Account/login", {"username": saved["username"], "password": saved["password"]})
    if status == 200:
        raise SystemExit("the original admin still logs in after the volume was removed")
    print("fresh volume has no admin and the old credentials no longer work")


def verify(base, state_path):
    with open(state_path, encoding="utf-8") as state:
        saved = json.load(state)
    token = login(base, saved["username"], saved["password"])
    status, body = request("GET", base + "/api/Library/libraries", token=token)
    if status != 200:
        raise SystemExit(f"library listing failed with HTTP {status}: {body[:200]}")
    libraries = json.loads(body)
    if not any(library.get("id") == saved["library_id"] and library.get("name") == "Comics" for library in libraries):
        raise SystemExit("the restored library is missing")
    if not series_present(base, token, "Smoke Series", timeout=10):
        raise SystemExit("the restored series is missing")
    print("restored admin, library and series verified")


def main():
    if len(sys.argv) < 2:
        raise SystemExit("usage: smoke-api.py fixture DIR | seed BASE STATE | gone BASE STATE | verify BASE STATE")
    command = sys.argv[1]
    if command == "fixture" and len(sys.argv) == 3:
        create_fixture(sys.argv[2])
    elif command == "seed" and len(sys.argv) == 4:
        seed(sys.argv[2], sys.argv[3])
    elif command == "gone" and len(sys.argv) == 4:
        gone(sys.argv[2], sys.argv[3])
    elif command == "verify" and len(sys.argv) == 4:
        verify(sys.argv[2], sys.argv[3])
    else:
        raise SystemExit(f"unknown command: {command}")


if __name__ == "__main__":
    main()
