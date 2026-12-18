import base64
import http.cookiejar
import json
import os
import re
import secrets
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

base, action, statefile = sys.argv[1:]
state = json.load(open(statefile)) if action not in ("seed",) else {}


class Client:
    def __init__(self):
        self.cookies = http.cookiejar.CookieJar()
        self.opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(self.cookies))
        self.api_key = None

    def request(self, path, method="GET", data=None, json_body=None, headers=None, expected=200, auth=True):
        headers = dict(headers or {})
        body = None
        if json_body is not None:
            body = json.dumps(json_body).encode()
            headers["Content-Type"] = "application/json"
        if data is not None:
            body = urllib.parse.urlencode(data).encode()
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        if auth and self.api_key:
            token = base64.b64encode(self.api_key.encode()).decode()
            headers["Authorization"] = f"Basic {token}"
        request = urllib.request.Request(base + path, data=body, headers=headers, method=method)
        try:
            response = self.opener.open(request, timeout=30)
            content = response.read().decode()
            status = response.status
        except urllib.error.HTTPError as error:
            content = error.read().decode()
            status = error.code
        assert status == expected, (method, path, status, expected, content[:400])
        return content

    def signup(self, username, password):
        return self.request("/signup", "POST", data={
            "username": username,
            "email": "",
            "password": password,
            "password_repeat": password,
            "location": "Europe/Moscow",
        }, auth=False)

    def login(self, username, password):
        self.request("/login", "POST", data={"username": username, "password": password}, auth=False)
        settings = self.request("/settings", auth=False)
        match = re.search(r'id="api-key-container"[^>]*\bvalue="([^"]+)"', settings)
        assert match, "API key was not shown on the settings page"
        self.api_key = match.group(1).strip()
        return settings

    def summary(self):
        return json.loads(self.request("/api/summary?interval=today&recompute=true"))

    def seed_heartbeats(self):
        now = int(time.time())
        heartbeats = []
        for offset in (20, 10, 0):
            heartbeats.append({
                "entity": "src/main.go",
                "type": "file",
                "category": "coding",
                "project": "home-server",
                "language": "Go",
                "editor": "Neovim",
                "operating_system": "Linux",
                "machine": "workstation",
                "is_write": offset == 20,
                "time": now - offset,
            })
        for heartbeat in heartbeats:
            response = self.request("/api/heartbeats", "POST", json_body=heartbeat, expected=201)
            assert json.loads(response)["responses"][0][1] == 201

    def verify_summary(self):
        summary = self.summary()
        projects = {item["key"] for item in summary.get("projects") or []}
        languages = {item["key"] for item in summary.get("languages") or []}
        assert state["project"] in projects, ("project missing", projects)
        assert state["language"] in languages, ("language missing", languages)
        user = json.loads(self.request("/api/compat/wakatime/v1/users/current"))
        assert user["data"]["id"] == state["username"]


if action == "seed":
    state = {
        "username": "alex",
        "password": secrets.token_hex(24),
        "project": "home-server",
        "language": "Go",
    }
    client = Client()
    client.signup(state["username"], state["password"])
    client.login(state["username"], state["password"])
    state["api_key"] = client.api_key
    client.seed_heartbeats()
    client.verify_summary()
    anonymous = Client()
    anonymous.request("/api/summary?interval=today", expected=401, auth=False)
    with open(statefile, "w") as output:
        json.dump(state, output)
    print("Wakapi API seed passed")
elif action == "closed":
    client = Client()
    password = secrets.token_hex(24)
    client.request("/signup", "POST", data={
        "username": "stranger",
        "email": "",
        "password": password,
        "password_repeat": password,
        "location": "Europe/Moscow",
    }, auth=False, expected=403)
    print("Wakapi closed registration passed")
elif action == "verify":
    client = Client()
    client.login(state["username"], state["password"])
    assert client.api_key == state["api_key"], "API key changed after restore"
    client.verify_summary()
    print("Wakapi restored data passed")
elif action == "gone":
    client = Client()
    client.api_key = state["api_key"]
    client.request("/api/summary?interval=today", expected=401, auth=False)
    client.request("/login", "POST", data={"username": state["username"], "password": state["password"]}, auth=False, expected=404)
    print("Wakapi removed volume check passed")
else:
    raise SystemExit(f"unknown action: {action}")
